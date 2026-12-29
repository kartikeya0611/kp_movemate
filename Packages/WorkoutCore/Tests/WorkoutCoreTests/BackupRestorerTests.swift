import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct BackupRestorerTests {
    /// How many rows of each model the store holds, in the order of `counts(of: BackupData)`.
    private func counts(in ctx: ModelContext) throws -> [Int] {
        [
            try ctx.fetchCount(FetchDescriptor<Exercise>()),
            try ctx.fetchCount(FetchDescriptor<PlanDay>()),
            try ctx.fetchCount(FetchDescriptor<PlanExercise>()),
            try ctx.fetchCount(FetchDescriptor<Workout>()),
            try ctx.fetchCount(FetchDescriptor<WorkoutExercise>()),
            try ctx.fetchCount(FetchDescriptor<WorkoutSet>()),
            try ctx.fetchCount(FetchDescriptor<BodyMetric>()),
        ]
    }

    private func counts(of data: BackupData) -> [Int] {
        [
            data.exercises.count, data.planDays.count, data.planExercises.count, data.workouts.count,
            data.workoutExercises.count, data.workoutSets.count, data.bodyMetrics.count,
        ]
    }

    private func expectStore(_ ctx: ModelContext, holds data: BackupData) throws {
        // A fresh context, so this is what was saved and not what is still in memory.
        let saved = ModelContext(ctx.container)
        #expect(try BackupReader.readAll(in: saved) == data.sorted())
        #expect(try counts(in: saved) == counts(of: data))
        #expect(!ctx.hasChanges)
    }

    /// The starter plan, a finished workout logged from one of its days, an unfinished one and a weighing.
    private func fill(_ ctx: ModelContext) throws {
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        let day = try #require(try ctx.fetch(FetchDescriptor<PlanDay>()).first)
        let exercise = try #require(day.exercises.first?.exercise)
        let done = logWorkout(ctx, exercise: exercise, startedAt: .now, sets: [(0, nil, .normal, 40, 10)])
        done.planDay = day
        logWorkout(ctx, exercise: exercise, startedAt: .now, sets: [(0, nil, .normal, 40, 8)], finished: false)
            .planDay = day
        ctx.insert(BodyMetric(measuredAt: .now, weightKg: 70))
        try ctx.save()
    }

    // MARK: Replacing

    @Test func intoEmpty() throws {
        let ctx = try makeContext()

        try BackupRestorer.replaceAll(in: ctx, with: makeFinishedBackupData())

        try expectStore(ctx, holds: makeFinishedBackupData())
    }

    @Test func overStarterData() throws {
        let ctx = try makeContext()
        try fill(ctx)

        try BackupRestorer.replaceAll(in: ctx, with: makeFinishedBackupData())

        try expectStore(ctx, holds: makeFinishedBackupData())
    }

    @Test func twice() throws {
        let ctx = try makeContext()
        try BackupRestorer.replaceAll(in: ctx, with: makeFinishedBackupData())

        try BackupRestorer.replaceAll(in: ctx, with: makeFinishedBackupData())
        try expectStore(ctx, holds: makeFinishedBackupData())

        // Another backup with some of the same ids: changed values, changed links and fewer rows.
        var other = makeFinishedBackupData()
        other.planDays[0].name = "Renamed"
        other.planExercises[0].planDay = other.planDays[1].id
        other.workouts[0].planDay = nil
        other.workouts.removeLast()
        other.workoutSets[0].exercise = other.exercises[1].id
        other.bodyMetrics = []
        try BackupRestorer.replaceAll(in: ctx, with: other)
        try expectStore(ctx, holds: other)
    }

    // MARK: Links

    /// Every relationship leads to the very object with the id the backup names.
    private func expectLinks(in ctx: ModelContext, of data: BackupData) throws {
        func byID<Model>(_ all: [Model], _ id: (Model) -> UUID) -> [UUID: Model] {
            Dictionary(all.map { (id($0), $0) }) { first, _ in first }
        }
        let exercises = byID(try ctx.fetch(FetchDescriptor<Exercise>())) { $0.id }
        let days = byID(try ctx.fetch(FetchDescriptor<PlanDay>())) { $0.id }
        let workouts = try ctx.fetch(FetchDescriptor<Workout>())
        func exercise(_ id: UUID?) -> Exercise? { id.flatMap { exercises[$0] } }

        for day in days.values {
            let rows = data.planExercises.filter { $0.planDay == day.id }
            #expect(Set(day.exercises.map(\.id)) == Set(rows.map(\.id)))
            for planned in day.exercises {
                let row = try #require(rows.first { $0.id == planned.id })
                #expect(planned.planDay === day)
                #expect(planned.exercise === exercise(row.exercise))
            }
        }
        #expect(workouts.count == data.workouts.count)
        for workout in workouts {
            let row = try #require(data.workouts.first { $0.id == workout.id })
            #expect(workout.planDay === row.planDay.flatMap { days[$0] })

            let slotRows = data.workoutExercises.filter { $0.workout == workout.id }
            #expect(Set(workout.exercises.map(\.id)) == Set(slotRows.map(\.id)))
            let setRows = data.workoutSets.filter { $0.workout == workout.id }
            #expect(Set(workout.sets.map(\.id)) == Set(setRows.map(\.id)))

            for slot in workout.exercises {
                let slotRow = try #require(slotRows.first { $0.id == slot.id })
                #expect(slot.workout === workout)
                #expect(slot.exercise === exercise(slotRow.exercise))
                let inSlot = data.workoutSets.filter { $0.workoutExercise == slot.id }
                #expect(Set(slot.sets.map(\.id)) == Set(inSlot.map(\.id)))
            }
            for set in workout.sets {
                let setRow = try #require(setRows.first { $0.id == set.id })
                #expect(set.workout === workout)
                #expect(set.workoutExercise?.id == setRow.workoutExercise)
                #expect(set.exercise === exercise(setRow.exercise))
            }
        }
    }

    @Test func everyLink() throws {
        let data = makeFinishedBackupData()
        try withTemporaryStore { url in
            do {
                let ctx = ModelContext(try WorkoutStore.makeContainer(url: url))
                try fill(ctx)
                try BackupRestorer.replaceAll(in: ctx, with: data)
                try expectLinks(in: ctx, of: data)
            }
            let reopened = ModelContext(try WorkoutStore.makeContainer(url: url))
            try expectLinks(in: reopened, of: data)
            try expectStore(reopened, holds: data)
        }
    }

    // MARK: Removing

    @Test func removeAll() throws {
        // With rows that have no parent, and an unfinished workout.
        let ctx = try makeContext()
        try BackupRestorer.replaceAll(in: ctx, with: makeBackupData())
        #expect(try counts(in: ctx) == counts(of: makeBackupData()))

        try BackupRestorer.removeAll(in: ctx)

        #expect(try counts(in: ModelContext(ctx.container)) == [0, 0, 0, 0, 0, 0, 0])
        #expect(!ctx.hasChanges)
    }

    // MARK: All or nothing

    /// The unfinished workouts with their slots and sets, which the reader leaves out: values and links.
    private func unfinished(in ctx: ModelContext) throws -> [String] {
        let open = FetchDescriptor<Workout>(predicate: #Predicate { $0.finishedAt == nil })
        return try ctx.fetch(open).flatMap { workout in
            ["\(workout.id) \(workout.title) \(workout.startedAt) \(workout.source) day \(workout.planDay?.id.uuidString ?? "-")"]
                + workout.sortedExercises.flatMap { slot in
                    ["slot \(slot.id) of \(slot.exercise?.id.uuidString ?? "-") \(slot.sortOrder) \(slot.targetSets)"]
                        + slot.sortedSets.map { set in
                            "set \(set.id) of \(set.exercise?.id.uuidString ?? "-") in \(set.workout?.id.uuidString ?? "-") "
                                + "\(set.setIndex) \(set.weightKg ?? 0) \(set.reps ?? 0) \(String(describing: set.completedAt))"
                        }
                }
        }
    }

    /// The "save failed … Code=513" lines this prints in the test log are expected.
    @Test func failingSave() throws {
        try withTemporaryStore { url in
            let writable = ModelContext(try WorkoutStore.makeContainer(url: url))
            try fill(writable)
            // Reading follows every link, so it also shows that none leads to a deleted row.
            let before = try BackupReader.readAll(in: writable)
            let unfinishedBefore = try unfinished(in: writable)
            #expect(unfinishedBefore.count == 3)
            let countsBefore = try counts(in: writable)

            let readOnly = try makeReadOnlyContext(url: url)
            @MainActor func expectUnchanged() throws {
                #expect(!readOnly.hasChanges)
                #expect(try BackupReader.readAll(in: readOnly) == before)
                #expect(try unfinished(in: readOnly) == unfinishedBefore)
                // Counted after those reads: SwiftData answers the first `fetchCount` after a rolled back delete
                // wrongly (0, say), though the rows are all there.
                #expect(try counts(in: readOnly) == countsBefore)
            }

            #expect(throws: (any Error).self) {
                try BackupRestorer.replaceAll(in: readOnly, with: makeFinishedBackupData())
            }
            try expectUnchanged()

            #expect(throws: (any Error).self) { try BackupRestorer.removeAll(in: readOnly) }
            try expectUnchanged()
        }
    }

    @Test func aLinkToNothingChangesNothing() throws {
        let ctx = try makeContext()
        try fill(ctx)
        let before = try BackupReader.readAll(in: ctx)
        var data = makeFinishedBackupData()
        data.workoutSets[0].exercise = backupID(999)

        #expect(throws: BackupFileError.damaged) { try BackupRestorer.replaceAll(in: ctx, with: data) }

        #expect(!ctx.hasChanges)
        #expect(try BackupReader.readAll(in: ctx) == before)
    }

    // MARK: Proving

    @Test func proves() async throws {
        #expect(try await BackupRestorer.proves(makeFinishedBackupData()))
    }

    /// An unfinished workout is restored but never read back, so this backup can't be proved.
    @Test func aDifferenceIsNotProved() async throws {
        #expect(try await BackupRestorer.proves(makeBackupData()) == false)
    }
}
