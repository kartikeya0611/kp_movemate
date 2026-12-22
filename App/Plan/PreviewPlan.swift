#if DEBUG
import SwiftData
import SwiftUI
import WorkoutCore

/// An in-memory store seeded with the bundled plan, for SwiftUI previews only.
@MainActor
enum PreviewPlan {
    static let container: ModelContainer = {
        do {
            let container = try WorkoutStore.makeContainer(inMemory: true)
            if let url = Bundle.main.url(forResource: "plan", withExtension: "json") {
                try PlanImporter.seedIfEmpty(context: container.mainContext, planData: Data(contentsOf: url))
            }
            return container
        } catch {
            fatalError("Preview store failed: \(error)")
        }
    }()

    static func day(named name: String) -> PlanDay {
        let days = (try? container.mainContext.fetch(FetchDescriptor<PlanDay>())) ?? []
        guard let day = days.first(where: { $0.name == name }) else { fatalError("No plan day named \(name)") }
        return day
    }

    /// A finished Push workout from yesterday with every row filled in, for the History previews.
    static func finishedWorkout() -> Workout {
        let context = container.mainContext
        let start = Date.now.addingTimeInterval(-86_400)
        do {
            if let done = try context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.finishedAt != nil })).first {
                return done
            }
            // Built by hand (not `WorkoutSession.start`) so it never clashes with the started preview workout.
            let workout = Workout(planDay: nil, title: "Push", startedAt: start, source: .app)
            context.insert(workout)
            let exercises = try context.fetch(FetchDescriptor<Exercise>(sortBy: [SortDescriptor(\.name)])).prefix(3)
            for (order, exercise) in exercises.enumerated() {
                _ = try WorkoutSession.addExercise(exercise, to: workout, completedAt: start, in: context)
                for set in workout.sets where set.exercise === exercise {
                    if exercise.kind == .cardio {
                        set.durationMinutes = 15
                        set.speedKmh = 5.5
                    } else {
                        set.weightKg = Double(40 + order * 10)
                        set.reps = 10
                    }
                }
            }
            workout.finishedAt = start.addingTimeInterval(55 * 60)
            try context.save()
            return workout
        } catch {
            fatalError("Preview history failed: \(error)")
        }
    }

    /// The Pull day started as a workout (the same one each call), for the active-workout previews.
    static func startedWorkout() -> Workout {
        let context = container.mainContext
        do {
            if let workout = try WorkoutSession.unfinished(in: context) {
                return workout
            }
            return try WorkoutSession.start(day: day(named: "Pull"), at: .now.addingTimeInterval(-18 * 60), in: context)
        } catch {
            fatalError("Preview workout failed: \(error)")
        }
    }
}
#endif
