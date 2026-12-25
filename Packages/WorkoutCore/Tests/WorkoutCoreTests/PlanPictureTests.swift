import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct PlanPictureTests {
    /// What the user logged, as text, to show that nothing about it changed.
    private func logged(_ ctx: ModelContext) throws -> [String] {
        try ctx.fetch(FetchDescriptor<Workout>()).map { workout in
            let sets = workout.sets.sorted { $0.rowOrder < $1.rowOrder }.map {
                "\($0.id) \($0.exercise?.name ?? "-") \($0.setIndex) \($0.weightKg ?? -1) \($0.reps ?? -1) \($0.isCompleted)"
            }
            let slots = workout.sortedExercises.map { "\($0.id) \($0.exercise?.name ?? "-") \($0.targetSets) \($0.sets.count)" }
            return "\(workout.id) \(workout.title) \(workout.startedAt) \(workout.isFinished) \(sets) \(slots)"
        }.sorted()
    }

    private func changeEverything(_ store: MuseStore) throws {
        let ctx = store.ctx
        let pull = try store.day("Pull")
        let removedRow = pull.sortedExercises[0]
        pull.sortedExercises[1].targetSets = 9
        pull.sortedExercises[1].exercise = try store.exercise("Leg Press")
        pull.name = "Pull A"
        pull.sortOrder = 8
        pull.notes = nil
        ctx.delete(removedRow)
        try ctx.save()
        try PlanEditor.deleteDay(try store.day("Legs"), in: ctx)
        let new = makeExercise("Machine Curl", in: ctx)
        store.addDay("Arms", order: 5, [new])
        let row = try store.exercise("Cable Row")
        row.name = "Low Row"
        row.primaryMuscles = ["lats", "biceps"]
        row.equipment = "machine"
        row.formCues = ["Elbows in"]
        row.isUnilateral = true
        row.defaultRestSeconds = 30
        try ctx.save()
    }

    private func checkRoundTrip(_ store: MuseStore, reopen: () throws -> ModelContext) throws {
        let pullWorkout = try store.logWorkout(from: "Pull", of: "Lat Pulldown").id
        let legsWorkout = try store.logWorkout(from: "Legs", of: "Leg Press").id
        let original = try store.picture()
        try changeEverything(store)
        #expect(try store.picture() != original)
        let history = try logged(store.ctx)

        // The picture goes through JSON, as it does in the app.
        let stored = try JSONDecoder().decode(PlanPicture.self, from: JSONEncoder().encode(original))
        try stored.restore(in: store.ctx)

        let ctx = try reopen()
        #expect(try PlanPicture.take(in: ctx) == original)
        let workouts = try ctx.fetch(FetchDescriptor<Workout>())
        #expect(workouts.first { $0.id == pullWorkout }?.planDay?.name == "Pull")
        #expect(workouts.first { $0.id == legsWorkout }?.planDay?.name == "Legs")
        // Exercise names came back too, so compare with the renamed one put back.
        #expect(try logged(ctx) == history.map { $0.replacingOccurrences(of: "Low Row", with: "Cable Row") })
        #expect(try ctx.fetch(FetchDescriptor<Exercise>()).first { $0.name == "Lat Pulldown" }?.demoVideoName == "pulldown-clip")
        #expect(try ctx.fetch(FetchDescriptor<PlanExercise>()).allSatisfy { $0.planDay != nil })
    }

    @Test func restoreGivesBackThePlan() throws {
        let store = try MuseStore()
        try checkRoundTrip(store) { store.ctx }
    }

    @Test func restoreGivesBackThePlanOnDisk() throws {
        try withTemporaryStore { url in
            let container = try WorkoutStore.makeContainer(url: url)
            let store = try MuseStore(context: ModelContext(container))
            try checkRoundTrip(store) { ModelContext(try WorkoutStore.makeContainer(url: url)) }
        }
    }

    @Test func demoVideoNameIsLeftAlone() throws {
        let store = try MuseStore()
        let original = try store.picture()
        try store.exercise("Leg Press").demoVideoName = "new-clip"
        try original.restore(in: store.ctx)
        #expect(try store.exercise("Leg Press").demoVideoName == "new-clip")
    }

    @Test func missingExerciseComesBack() throws {
        let store = try MuseStore()
        let original = try store.picture()
        let legPress = try store.exercise("Leg Press")
        store.ctx.delete(try store.day("Legs"))
        store.ctx.delete(legPress)
        try store.ctx.save()
        try original.restore(in: store.ctx)
        #expect(try store.picture() == original)
        #expect(try store.day("Legs").exercises.first?.exercise?.name == "Leg Press")
    }

    @Test func workoutsSinceKeepTheirLinkAndDeletedOnesStayGone() throws {
        let store = try MuseStore()
        let deleted = try store.logWorkout(from: "Pull", of: "Lat Pulldown")
        let original = try store.picture()
        store.ctx.delete(deleted)
        let later = try store.logWorkout(from: "Pull", of: "Cable Row", finished: false)
        try original.restore(in: store.ctx)
        #expect(try store.ctx.fetch(FetchDescriptor<Workout>()).map(\.id) == [later.id])
        #expect(later.planDay?.name == "Pull")
        #expect(later.isFinished == false)
    }

    @Test func failedSaveChangesNothing() throws {
        try withTemporaryStore { url in
            let original: PlanPicture
            do {
                let store = try MuseStore(context: ModelContext(try WorkoutStore.makeContainer(url: url)))
                try store.logWorkout(from: "Legs", of: "Leg Press")
                original = try store.picture()
                try changeEverything(store)
            }
            let ctx = try makeReadOnlyContext(url: url)
            let changed = try PlanPicture.take(in: ctx)
            let history = try logged(ctx)
            #expect(throws: (any Error).self) { try original.restore(in: ctx) }
            #expect(ctx.hasChanges == false)
            #expect(try PlanPicture.take(in: ctx) == changed)
            #expect(try logged(ctx) == history)
        }
    }
}
