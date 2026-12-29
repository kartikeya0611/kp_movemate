import Foundation
import SwiftData
import Synchronization

/// Copies the store into the rows of a backup. It only reads: nothing is changed or saved.
///
/// Everything goes in but unfinished workouts, with every slot and set that belongs to one.
///
/// `read()` reads in small slices on the main actor, each with a fresh `ModelContext`, as `MuseExporter` does and
/// for the reasons given there, so it too relies on every save and delete being on the main actor. Unlike what is
/// shared with Muse, a backup must be one moment of the store, or its links could point to rows it doesn't have.
/// So a save between two slices starts the read again, and if saves keep coming it is read in one go.
///
/// It also relies on plan days and exercises being unlinked (or proved unused) before they are deleted, as
/// `PlanEditor.removeDay` does: reading a link left behind to a deleted row stops the app.
public struct BackupReader: Sendable {
    /// Reads in slices before reading in one go.
    private static let tries = 3

    /// For tests: called on the main actor after each slice.
    @TaskLocal static var onSliceEnd: (@MainActor @Sendable () -> Void)?

    private let modelContainer: ModelContainer

    public init(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
    }

    @concurrent
    public func read() async throws -> BackupData {
        let saves = Atomic(0)
        // Posted on the saving thread, before the save returns. Other containers' saves don't count.
        let observer = NotificationCenter.default.addObserver(
            forName: ModelContext.didSave, object: nil, queue: nil
        ) { [modelContainer] note in
            if (note.object as? ModelContext)?.container === modelContainer {
                saves.add(1, ordering: .sequentiallyConsistent)
            }
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        for _ in 0..<Self.tries {
            let savesBefore = saves.load(ordering: .sequentiallyConsistent)
            let data = try await readInSlices()
            if saves.load(ordering: .sequentiallyConsistent) == savesBefore { return data.sorted() }
        }
        try Task.checkCancellation()
        return try await Self.slice(of: modelContainer) { try Self.readAll(in: $0) }
    }

    /// Everything in one go, for the proof, restoring and launch. Must run where `context` belongs.
    /// It includes the context's unsaved changes, so save first when that matters.
    static func readAll(in context: ModelContext) throws -> BackupData {
        var data = try workouts(matching: #Predicate { $0.finishedAt != nil }, in: context)
        for part in Part.allCases {
            data.append(try rows(of: part, in: context))
        }
        return data.sorted()
    }

    // MARK: Slices

    @concurrent
    private func readInSlices() async throws -> BackupData {
        // The ids are read first: unlike an offset, they still point at the same workouts after a delete.
        let ids = try await Self.slice(of: modelContainer) { context in
            try context.fetchIdentifiers(FetchDescriptor<Workout>(predicate: #Predicate { $0.finishedAt != nil }))
        }
        var data = BackupData.empty
        for start in stride(from: 0, to: ids.count, by: MuseExporter.sliceSize) {
            try Task.checkCancellation()
            let wanted = Array(ids[start..<min(start + MuseExporter.sliceSize, ids.count)])
            data.append(try await Self.slice(of: modelContainer) { context in
                try Self.workouts(
                    matching: #Predicate { wanted.contains($0.persistentModelID) && $0.finishedAt != nil },
                    in: context)
            })
        }
        for part in Part.allCases {
            try Task.checkCancellation()
            data.append(try await Self.slice(of: modelContainer) { try Self.rows(of: part, in: $0) })
        }
        return data
    }

    /// Runs `read` on a fresh context. It is synchronous, so nothing else runs on the main actor meanwhile,
    /// and it must return plain values only.
    @MainActor
    private static func slice<Value: Sendable>(
        of container: ModelContainer, _ read: @Sendable (ModelContext) throws -> Value
    ) throws -> Value {
        // The pool lets go of the context and its models before the slice ends.
        let value = try autoreleasepool { try read(ModelContext(container)) }
        onSliceEnd?()
        return value
    }

    // MARK: Reading

    /// What isn't reached through a finished workout. Each is read in one slice.
    private enum Part: CaseIterable, Sendable {
        case withoutWorkout, exercises, plan, body
    }

    private static func rows(of part: Part, in context: ModelContext) throws -> BackupData {
        var data = BackupData.empty
        switch part {
        case .withoutWorkout:
            let slots = FetchDescriptor<WorkoutExercise>(predicate: #Predicate { $0.workout == nil })
            data.workoutExercises = try context.fetch(slots).map(row)
            let sets = FetchDescriptor<WorkoutSet>(predicate: #Predicate { $0.workout == nil })
            data.workoutSets = rows(of: try context.fetch(sets))
        case .exercises:
            data.exercises = try context.fetch(FetchDescriptor<Exercise>()).map(row)
        case .plan:
            data.planDays = try context.fetch(FetchDescriptor<PlanDay>()).map(row)
            data.planExercises = try context.fetch(FetchDescriptor<PlanExercise>()).map(row)
        case .body:
            data.bodyMetrics = try context.fetch(FetchDescriptor<BodyMetric>()).map(row)
        }
        return data
    }

    /// These workouts with their slots and sets. `predicate` must match finished workouts only.
    private static func workouts(
        matching predicate: Predicate<Workout>, in context: ModelContext
    ) throws -> BackupData {
        var descriptor = FetchDescriptor<Workout>(predicate: predicate)
        descriptor.relationshipKeyPathsForPrefetching = [\.sets, \.exercises]
        let workouts = try context.fetch(descriptor)
        var data = BackupData.empty
        data.workouts = workouts.map(row)
        data.workoutExercises = workouts.flatMap(\.exercises).map(row)
        data.workoutSets = rows(of: workouts.flatMap(\.sets))
        return data
    }

    /// The rows of `sets`, without those in a slot of an unfinished workout.
    private static func rows(of sets: [WorkoutSet]) -> [WorkoutSetRow] {
        sets.filter { $0.workoutExercise?.workout?.isFinished != false }.map(row)
    }

    // MARK: Rows

    private static func row(_ exercise: Exercise) -> ExerciseRow {
        ExerciseRow(
            id: exercise.id,
            name: exercise.name,
            primaryMuscles: exercise.primaryMuscles,
            equipment: exercise.equipment,
            demoVideoName: exercise.demoVideoName,
            formCues: exercise.formCues,
            isUnilateral: exercise.isUnilateral,
            defaultRestSeconds: exercise.defaultRestSeconds)
    }

    private static func row(_ day: PlanDay) -> PlanDayRow {
        PlanDayRow(id: day.id, name: day.name, sortOrder: day.sortOrder, notes: day.notes)
    }

    private static func row(_ planned: PlanExercise) -> PlanExerciseRow {
        PlanExerciseRow(
            id: planned.id,
            planDay: planned.planDay?.id,
            exercise: planned.exercise?.id,
            sortOrder: planned.sortOrder,
            targetSets: planned.targetSets,
            repRangeLow: planned.repRangeLow,
            repRangeHigh: planned.repRangeHigh,
            restSeconds: planned.restSeconds,
            notes: planned.notes,
            supersetGroup: planned.supersetGroup)
    }

    private static func row(_ workout: Workout) -> WorkoutRow {
        WorkoutRow(
            id: workout.id,
            planDay: workout.planDay?.id,
            title: workout.title,
            startedAt: workout.startedAt,
            finishedAt: workout.finishedAt,
            durationMinutes: workout.durationMinutes,
            source: workout.source,
            notes: workout.notes)
    }

    private static func row(_ slot: WorkoutExercise) -> WorkoutExerciseRow {
        WorkoutExerciseRow(
            id: slot.id,
            workout: slot.workout?.id,
            exercise: slot.exercise?.id,
            sortOrder: slot.sortOrder,
            targetSets: slot.targetSets,
            repRangeLow: slot.repRangeLow,
            repRangeHigh: slot.repRangeHigh,
            restSeconds: slot.restSeconds,
            notes: slot.notes,
            supersetGroup: slot.supersetGroup)
    }

    private static func row(_ set: WorkoutSet) -> WorkoutSetRow {
        WorkoutSetRow(
            id: set.id,
            workout: set.workout?.id,
            workoutExercise: set.workoutExercise?.id,
            rowOrder: set.rowOrder,
            exercise: set.exercise?.id,
            setIndex: set.setIndex,
            setType: set.setType,
            weightKg: set.weightKg,
            reps: set.reps,
            side: set.side,
            durationMinutes: set.durationMinutes,
            speedKmh: set.speedKmh,
            inclinePercent: set.inclinePercent,
            completedAt: set.completedAt,
            targetRestSeconds: set.targetRestSeconds,
            actualRestSeconds: set.actualRestSeconds)
    }

    private static func row(_ metric: BodyMetric) -> BodyMetricRow {
        BodyMetricRow(
            id: metric.id, measuredAt: metric.measuredAt, weightKg: metric.weightKg, waistCm: metric.waistCm)
    }
}

private extension BackupData {
    static var empty: BackupData {
        BackupData(
            exercises: [], planDays: [], planExercises: [], workouts: [], workoutExercises: [],
            workoutSets: [], bodyMetrics: [])
    }

    mutating func append(_ other: BackupData) {
        exercises += other.exercises
        planDays += other.planDays
        planExercises += other.planExercises
        workouts += other.workouts
        workoutExercises += other.workoutExercises
        workoutSets += other.workoutSets
        bodyMetrics += other.bodyMetrics
    }
}
