import Foundation
import SwiftData
import Synchronization
import Testing
@testable import WorkoutCore

@MainActor
struct BackupReaderTests {
    private func makeContainer() throws -> ModelContainer {
        try WorkoutStore.makeContainer(inMemory: true)
    }

    /// Puts the rows of `data` into the store as models, with their ids and links.
    private func insert(_ data: BackupData, into ctx: ModelContext) throws {
        var exercises: [UUID: Exercise] = [:]
        for row in data.exercises {
            let exercise = Exercise(
                name: row.name, primaryMuscles: row.primaryMuscles, equipment: row.equipment,
                demoVideoName: row.demoVideoName, formCues: row.formCues, isUnilateral: row.isUnilateral,
                defaultRestSeconds: row.defaultRestSeconds)
            exercise.id = row.id
            ctx.insert(exercise)
            exercises[row.id] = exercise
        }
        var days: [UUID: PlanDay] = [:]
        for row in data.planDays {
            let day = PlanDay(name: row.name, sortOrder: row.sortOrder, notes: row.notes)
            day.id = row.id
            ctx.insert(day)
            days[row.id] = day
        }
        for row in data.planExercises {
            let planned = PlanExercise(
                exercise: nil, sortOrder: row.sortOrder, targetSets: row.targetSets,
                repRangeLow: row.repRangeLow, repRangeHigh: row.repRangeHigh, restSeconds: row.restSeconds,
                notes: row.notes, supersetGroup: row.supersetGroup)
            planned.id = row.id
            ctx.insert(planned)
            planned.planDay = row.planDay.flatMap { days[$0] }
            planned.exercise = row.exercise.flatMap { exercises[$0] }
        }
        var workouts: [UUID: Workout] = [:]
        for row in data.workouts {
            let workout = Workout(
                planDay: nil, title: row.title, startedAt: row.startedAt, finishedAt: row.finishedAt,
                durationMinutes: row.durationMinutes, source: row.source, notes: row.notes)
            workout.id = row.id
            ctx.insert(workout)
            workout.planDay = row.planDay.flatMap { days[$0] }
            workouts[row.id] = workout
        }
        var slots: [UUID: WorkoutExercise] = [:]
        for row in data.workoutExercises {
            let slot = WorkoutExercise(
                exercise: nil, sortOrder: row.sortOrder, targetSets: row.targetSets,
                repRangeLow: row.repRangeLow, repRangeHigh: row.repRangeHigh, restSeconds: row.restSeconds,
                notes: row.notes, supersetGroup: row.supersetGroup)
            slot.id = row.id
            ctx.insert(slot)
            slot.workout = row.workout.flatMap { workouts[$0] }
            slot.exercise = row.exercise.flatMap { exercises[$0] }
            slots[row.id] = slot
        }
        for row in data.workoutSets {
            let set = WorkoutSet(
                exercise: nil, setIndex: row.setIndex, setType: row.setType, weightKg: row.weightKg,
                reps: row.reps, side: row.side, durationMinutes: row.durationMinutes, speedKmh: row.speedKmh,
                inclinePercent: row.inclinePercent, completedAt: row.completedAt,
                targetRestSeconds: row.targetRestSeconds, actualRestSeconds: row.actualRestSeconds)
            set.id = row.id
            set.rowOrder = row.rowOrder
            ctx.insert(set)
            set.workout = row.workout.flatMap { workouts[$0] }
            set.workoutExercise = row.workoutExercise.flatMap { slots[$0] }
            set.exercise = row.exercise.flatMap { exercises[$0] }
        }
        for row in data.bodyMetrics {
            let metric = BodyMetric(measuredAt: row.measuredAt, weightKg: row.weightKg, waistCm: row.waistCm)
            metric.id = row.id
            ctx.insert(metric)
        }
        try ctx.save()
    }

    /// The made-up backup without its unfinished workout, which a backup never holds.
    private func finishedData() -> BackupData {
        var data = makeBackupData()
        for index in data.workouts.indices where data.workouts[index].finishedAt == nil {
            data.workouts[index].finishedAt = data.workouts[index].startedAt.addingTimeInterval(60)
        }
        return data
    }

    private func filled(_ data: BackupData) throws -> ModelContainer {
        let container = try makeContainer()
        try insert(data, into: ModelContext(container))
        return container
    }

    @Test func everyField() async throws {
        let container = try filled(finishedData())

        let read = try await BackupReader(modelContainer: container).read()

        #expect(read == finishedData().sorted())
    }

    @Test func readAllMatchesRead() async throws {
        let container = try filled(finishedData())
        let read = try await BackupReader(modelContainer: container).read()

        let inMainContext = try BackupReader.readAll(in: container.mainContext)
        let offTheMainActor = try await Task.detached {
            try BackupReader.readAll(in: ModelContext(container))
        }.value

        #expect(inMainContext == read)
        #expect(offTheMainActor == read)
    }

    @Test func unfinishedLeftOut() async throws {
        let container = try makeContainer()
        let ctx = ModelContext(container)
        let row = makeExercise("Cable Row", in: ctx)
        let curl = makeExercise("Cable Curl", in: ctx)
        let done = logWorkout(ctx, exercise: row, startedAt: .now, sets: [(0, nil, .normal, 40, 10)])
        let open = logWorkout(ctx, exercise: curl, startedAt: .now, sets: [(0, nil, .normal, 20, 8)], finished: false)
        let openSlot = try #require(open.exercises.first)
        // Sets that belong to the unfinished workout by one link only.
        for (workout, slot) in [(open, nil), (nil, openSlot), (done, openSlot)] as [(Workout?, WorkoutExercise?)] {
            let stray = WorkoutSet(exercise: curl, setIndex: 1)
            ctx.insert(stray)
            stray.workout = workout
            stray.workoutExercise = slot
        }
        try ctx.save()

        let read = try await BackupReader(modelContainer: container).read()

        let doneSlot = try #require(done.exercises.first)
        let doneSet = try #require(done.sets.first { $0.workoutExercise === doneSlot })
        #expect(read.workouts.map(\.id) == [done.id])
        #expect(read.workoutExercises.map(\.id) == [doneSlot.id])
        #expect(read.workoutSets.map(\.id) == [doneSet.id])
        #expect(Set(read.exercises.map(\.id)) == [row.id, curl.id])
        #expect(read.linksAreSound)
    }

    /// Every way a slot or set can be missing its workout or slot.
    @Test func rowsWithoutParents() async throws {
        var data = finishedData()
        let finished = data.workouts[0].id
        let orphanSlot = data.workoutExercises[2].id
        func set(_ number: Int, workout: UUID?, slot: UUID?) -> WorkoutSetRow {
            var row = data.workoutSets[2]
            row.id = backupID(number)
            row.workout = workout
            row.workoutExercise = slot
            return row
        }
        data.workoutSets += [
            set(611, workout: nil, slot: data.workoutExercises[0].id),
            set(612, workout: finished, slot: nil),
            set(613, workout: nil, slot: orphanSlot),
            set(614, workout: finished, slot: orphanSlot),
        ]
        let container = try filled(data)

        let read = try await BackupReader(modelContainer: container).read()

        #expect(read == data.sorted())
    }

    /// A store with `count` finished workouts of one set each, all logged from one plan day.
    private func store(workouts count: Int) throws -> ModelContainer {
        let container = try makeContainer()
        let ctx = ModelContext(container)
        let row = makeExercise("Cable Row", in: ctx)
        let day = PlanDay(name: "Pull", sortOrder: 1, notes: nil)
        ctx.insert(day)
        for number in 0..<count {
            let workout = logWorkout(
                ctx, exercise: row, startedAt: Date(timeIntervalSinceReferenceDate: Double(number) * 86_400),
                sets: [(0, nil, .normal, 40, 10)])
            workout.planDay = day
        }
        try ctx.save()
        return container
    }

    /// Reads with `afterSlice` run after each slice, given the slice's number from 1.
    private func read(
        _ container: ModelContainer, afterSlice: @escaping @MainActor @Sendable (Int) -> Void
    ) async throws -> (data: BackupData, slices: Int) {
        var slices = 0
        let data = try await BackupReader.$onSliceEnd.withValue({
            slices += 1
            afterSlice(slices)
        }, operation: { try await BackupReader(modelContainer: container).read() })
        return (data, slices)
    }

    /// The slices of one undisturbed read: the ids, the workouts two at a time, then the rows without a
    /// workout, the library, the plan and the body.
    private func slicesForOneRead(workouts: Int) -> Int {
        1 + (workouts + 1) / 2 + 4
    }

    private func checkPassesTheFileChecks(_ data: BackupData) throws {
        let file = try BackupFile.encode(data, createdAt: .now, appVersion: "0.1.0", install: "3f9a2c1b")
        #expect(try BackupFile.read(file.bytes).data == data)
    }

    @Test func undisturbed() async throws {
        let container = try store(workouts: 5)

        let result = try await read(container) { _ in }

        #expect(result.slices == slicesForOneRead(workouts: 5))
        #expect(result.data.workouts.count == 5)
        #expect(result.data.workoutSets.count == 5)
    }

    @Test func saveInTheMiddle() async throws {
        let container = try store(workouts: 6)
        let ctx = container.mainContext

        // After the ids and the first two workouts: they are copied, with their link to the day.
        let result = try await read(container) { slice in
            guard slice == 2 else { return }
            #expect(throws: Never.self) {
                let workouts = try ctx.fetch(FetchDescriptor<Workout>(sortBy: [SortDescriptor(\.startedAt)]))
                let day = try #require(workouts.first?.planDay)
                PlanEditor.removeDay(day, workouts: workouts, in: ctx)
                ctx.delete(try #require(workouts.first))
                try ctx.save()
            }
        }

        #expect(result.data.workouts.count == 5)
        #expect(result.data.workoutSets.count == 5)
        #expect(result.data.planDays.isEmpty)
        #expect(result.data.workouts.allSatisfy { $0.planDay == nil })
        #expect(result.slices == slicesForOneRead(workouts: 6) + slicesForOneRead(workouts: 5))
        try checkPassesTheFileChecks(result.data)
    }

    @Test func saveInEverySlice() async throws {
        let container = try store(workouts: 4)
        let ctx = container.mainContext

        let result = try await read(container) { slice in
            ctx.insert(BodyMetric(measuredAt: Date(timeIntervalSinceReferenceDate: Double(slice)), weightKg: 70))
            #expect(throws: Never.self) { try ctx.save() }
        }

        // Three tries, then everything in one slice, which holds all that was saved before it.
        #expect(result.slices == 3 * slicesForOneRead(workouts: 4) + 1)
        #expect(result.data.bodyMetrics.count == result.slices - 1)
        #expect(result.data.workouts.count == 4)
        try checkPassesTheFileChecks(result.data)
    }

    @Test func aSaveInAnotherStoreDoesNotCount() async throws {
        let container = try store(workouts: 2)
        let other = try makeContainer()

        let result = try await read(container) { _ in
            other.mainContext.insert(BodyMetric(measuredAt: .now, weightKg: 70))
            #expect(throws: Never.self) { try other.mainContext.save() }
        }

        #expect(result.slices == slicesForOneRead(workouts: 2))
    }

    @Test func nothingSaved() async throws {
        let container = try filled(makeBackupData())
        let saves = Mutex(0)
        let observer = NotificationCenter.default.addObserver(
            forName: ModelContext.didSave, object: nil, queue: nil
        ) { note in
            if (note.object as? ModelContext)?.container === container { saves.withLock { $0 += 1 } }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        let context = ModelContext(container)

        _ = try await BackupReader(modelContainer: container).read()
        _ = try BackupReader.readAll(in: context)
        _ = try BackupReader.readAll(in: container.mainContext)

        #expect(saves.withLock { $0 } == 0)
        #expect(!context.hasChanges)
        #expect(!container.mainContext.hasChanges)
    }
}
