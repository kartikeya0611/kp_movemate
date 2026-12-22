import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct MigrationTests {
    /// Slice 1 created the phone's store from a plain model list (no versioned schema),
    /// so the test writes the V1 store both ways.
    @Test(arguments: [true, false])
    func v1StoreOpensWithV2(versioned: Bool) throws {
        let dir = URL.temporaryDirectory.appending(path: "MigrationTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "store.sqlite")

        do {
            let schema = versioned
                ? Schema(versionedSchema: WorkoutSchemaV1.self)
                : Schema(WorkoutSchemaV1.models)
            let v1 = try ModelContainer(for: schema, configurations: ModelConfiguration(url: url))
            let ctx = ModelContext(v1)
            let exercise = WorkoutSchemaV1.Exercise(
                name: "Lat Pulldown", primaryMuscles: ["back"], equipment: "cable",
                formCues: [], isUnilateral: false, defaultRestSeconds: 150
            )
            let day = WorkoutSchemaV1.PlanDay(name: "Pull", sortOrder: 1, notes: nil)
            let slot = WorkoutSchemaV1.PlanExercise(
                exercise: exercise, sortOrder: 0, targetSets: 3, repRangeLow: 8, repRangeHigh: 12,
                restSeconds: 150, notes: ""
            )
            ctx.insert(day)
            ctx.insert(exercise)
            day.exercises.append(slot)
            let workout = WorkoutSchemaV1.Workout(
                planDay: day, title: "Pull", startedAt: .now, finishedAt: .now, source: .museImport
            )
            ctx.insert(workout)
            workout.sets.append(WorkoutSchemaV1.WorkoutSet(
                exercise: exercise, setIndex: 0, weightKg: 70, reps: 10, completedAt: .now
            ))
            try ctx.save()
        }

        let container = try WorkoutStore.makeContainer(url: url)
        let ctx = ModelContext(container)
        let days = try ctx.fetch(FetchDescriptor<PlanDay>())
        #expect(days.count == 1)
        #expect(days.first?.name == "Pull")
        #expect(try ctx.fetchCount(FetchDescriptor<Exercise>()) == 1)
        #expect(days.first?.sortedExercises.first?.exercise?.name == "Lat Pulldown")
        let workouts = try ctx.fetch(FetchDescriptor<Workout>())
        #expect(workouts.count == 1)
        let set = try #require(workouts.first?.sets.first)
        #expect(set.isCompleted)
        #expect(set.rowOrder == 0)
        #expect(set.workoutExercise == nil)
        #expect(set.weightKg == 70 && set.reps == 10)
        #expect(workouts.first?.exercises.isEmpty == true)
    }

    /// A store written by slice 1's own code (seeded plan only). Guards the frozen V1 copies:
    /// if they drift from what slice 1 wrote, this store no longer opens.
    @Test func realSlice1StoreOpens() throws {
        let fixture = try #require(Bundle.module.url(forResource: "Fixtures/slice1", withExtension: "store"))
        let dir = URL.temporaryDirectory.appending(path: "MigrationTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "slice1.store")
        try FileManager.default.copyItem(at: fixture, to: url)

        let ctx = ModelContext(try WorkoutStore.makeContainer(url: url))
        #expect(try ctx.fetchCount(FetchDescriptor<PlanDay>()) == 5)
        #expect(try ctx.fetchCount(FetchDescriptor<Exercise>()) == 36)
    }

    @Test func workoutDeleteCascades() throws {
        let ctx = try makeContext()
        let exercise = Exercise(
            name: "Lat Pulldown", primaryMuscles: ["back"], equipment: "cable",
            formCues: [], isUnilateral: false, defaultRestSeconds: 150
        )
        let workout = Workout(planDay: nil, title: "Pull", startedAt: .now, source: .app)
        let slot = WorkoutExercise(
            exercise: exercise, sortOrder: 0, targetSets: 2, repRangeLow: 8, repRangeHigh: 12,
            restSeconds: 150, notes: ""
        )
        ctx.insert(exercise)
        ctx.insert(workout)
        workout.exercises.append(slot)
        for index in 0..<2 {
            let set = WorkoutSet(exercise: exercise, setIndex: index)
            set.rowOrder = index
            slot.sets.append(set)
            workout.sets.append(set)
        }
        try ctx.save()
        #expect(try ctx.fetchCount(FetchDescriptor<WorkoutSet>()) == 2)

        ctx.delete(workout)
        try ctx.save()
        #expect(try ctx.fetchCount(FetchDescriptor<WorkoutExercise>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<WorkoutSet>()) == 0)
    }

    @Test func cardioKindIsCaseInsensitive() {
        let walk = Exercise(
            name: "Treadmill Walk", primaryMuscles: [" Cardio "], equipment: "treadmill",
            formCues: [], isUnilateral: false, defaultRestSeconds: 0
        )
        #expect(walk.kind == .cardio)
    }
}
