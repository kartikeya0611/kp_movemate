#if DEBUG
import Foundation
import SwiftData
import WorkoutCore

/// Made-up workouts, only together with `-uiTestInMemory`, so the real store is never touched.
/// `-uiTestManyWorkouts`: three years of them, to try the calendar and History with a lot in them.
/// `-uiTestDaysDone 2`: the plan's first two days, done this week.
@MainActor
enum ManyWorkouts {
    static func addIfAsked(in context: ModelContext) {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-uiTestInMemory") else { return }
        let hasMany = arguments.contains("-uiTestManyWorkouts")
        let daysDone = UserDefaults.standard.integer(forKey: "uiTestDaysDone")
        guard hasMany || daysDone > 0 else { return }
        do {
            guard try context.fetchCount(FetchDescriptor<Workout>()) == 0 else { return }
            if hasMany {
                try add(in: context)
            } else {
                try addThisWeek(daysDone, in: context)
            }
            try context.save()
        } catch {
            fatalError("Making up workouts failed: \(error)")
        }
    }

    /// Four days a week back from yesterday, taking the plan's days in turn, and a walk on the latest one.
    /// Built by hand and saved once: `WorkoutSession` saves at every step, which would take far too long.
    private static func add(in context: ModelContext) throws {
        let days = PlanImporter.inPlanOrder(try context.fetch(FetchDescriptor<PlanDay>()))
        guard !days.isEmpty else { return }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)

        /// `time` on the day that is `daysAgo` before today.
        func date(daysAgo: Int, hour: Int, minute: Int) -> Date {
            let day = calendar.date(byAdding: .day, value: -daysAgo, to: today) ?? today
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
        }

        let daysAgo = (1...3 * 365).filter { [1, 3, 5, 6].contains($0 % 7) }
        // Oldest first, so that the plan's days come round in their order.
        for (index, ago) in daysAgo.reversed().enumerated() {
            let day = days[index % days.count]
            let start = date(daysAgo: ago, hour: 8, minute: 10)
            add(day, start: start, in: context)
        }

        let walks = try context.fetch(FetchDescriptor<Exercise>(sortBy: [SortDescriptor(\.name)]))
        let walk = add(
            "Treadmill Walk", planDay: nil, start: date(daysAgo: 1, hour: 18, minute: 30), minutes: 30, in: context)
        add(walks.first { $0.kind == .cardio }, sets: 1, order: 1, to: walk, in: context)
    }

    /// One a day from Monday, the rest today.
    private static func addThisWeek(_ count: Int, in context: ModelContext) throws {
        let days = PlanImporter.inPlanOrder(try context.fetch(FetchDescriptor<PlanDay>())).prefix(count)
        let dates = CalendarWeek.days(containing: .now).filter { $0 <= .now }
        for (index, day) in days.enumerated() {
            add(day, start: dates[min(index, dates.count - 1)].addingTimeInterval(Double(index) * 60), in: context)
        }
    }

    /// The whole of a plan day, done.
    private static func add(_ day: PlanDay, start: Date, in context: ModelContext) {
        let workout = add(day.name, planDay: day, start: start, minutes: 58, in: context)
        for planItem in day.sortedExercises {
            add(planItem.exercise, sets: planItem.targetSets, order: planItem.sortOrder, to: workout, in: context)
        }
    }

    private static func add(
        _ title: String, planDay: PlanDay?, start: Date, minutes: Int, in context: ModelContext
    ) -> Workout {
        let workout = Workout(
            planDay: planDay, title: title, startedAt: start,
            finishedAt: start.addingTimeInterval(Double(minutes) * 60), source: .app)
        context.insert(workout)
        return workout
    }

    /// Every set ticked, with a round weight; left and right for an exercise done one side at a time.
    private static func add(
        _ exercise: Exercise?, sets: Int, order: Int, to workout: Workout, in context: ModelContext
    ) {
        let isCardio = exercise?.kind == .cardio
        let item = WorkoutExercise(
            exercise: exercise, sortOrder: order, targetSets: sets, repRangeLow: isCardio ? nil : 8,
            repRangeHigh: isCardio ? nil : 12, restSeconds: 90, notes: "")
        context.insert(item)
        item.workout = workout

        let sides: [Side?] = exercise?.isUnilateral == true && !isCardio ? [.left, .right] : [nil]
        var rowOrder = 0
        for setIndex in 0..<sets {
            for side in sides {
                let row = WorkoutSet(
                    exercise: exercise, setIndex: setIndex, weightKg: isCardio ? nil : Double(20 + order * 5),
                    reps: isCardio ? nil : 10, side: side, durationMinutes: isCardio ? 30 : nil,
                    speedKmh: isCardio ? 5 : nil,
                    completedAt: workout.startedAt.addingTimeInterval(Double(order * 300 + setIndex * 90)))
                row.rowOrder = rowOrder
                rowOrder += 1
                context.insert(row)
                row.workoutExercise = item
                row.workout = workout
            }
        }
    }
}
#endif
