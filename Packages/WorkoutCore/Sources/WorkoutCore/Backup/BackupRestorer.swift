import Foundation
import SwiftData

/// Writes a backup into a store, and proves that a backup can be restored.
///
/// A restore replaces everything, in one save: the store ends up holding the backup, or stays as it was. Like
/// every save and delete in the app, that happens on the main actor; only a temporary in-memory store is
/// written off it, to prove a backup.
///
/// The data must come from `BackupFile.read` or `BackupReader`. Numbers that aren't finite are not refused
/// here, and the store would not keep them as they are.
enum BackupRestorer {
    /// Replaces everything in the store with `data`, with the ids it has there. On any error the store is as it
    /// was. A backup with a repeated id or a link to a row it doesn't have is refused before any row is touched.
    @MainActor
    static func replaceAll(in context: ModelContext, with data: BackupData) throws {
        try PlanEditor.saveOrRollback(in: context) {
            try replaceUnsaved(in: context, with: data)
        }
    }

    /// Empties the store: one save, or nothing.
    @MainActor
    static func removeAll(in context: ModelContext) throws {
        try PlanEditor.saveOrRollback(in: context) {
            try deleteEverything(in: context)
        }
    }

    /// Restores into a temporary in-memory store, off the main actor, and reads it back. False: what comes back
    /// differs from `data`. The user's own store isn't touched.
    @concurrent
    static func proves(_ data: BackupData) async throws -> Bool {
        let container = try WorkoutStore.makeContainer(inMemory: true)
        let context = ModelContext(container)
        try replaceUnsaved(in: context, with: data)
        try context.save()
        // A fresh context, so what is compared is what was saved.
        return try BackupReader.readAll(in: ModelContext(container)) == data.sorted()
    }

    /// The restore without its save, so the proof runs the same code as a real one.
    private static func replaceUnsaved(in context: ModelContext, with data: BackupData) throws {
        guard data.linksAreSound else { throw BackupFileError.damaged }
        try deleteEverything(in: context)
        insert(data, into: context)
    }

    // MARK: Deleting

    /// Deletes every row, so none is left with a link to a deleted one (several links have no inverse, and
    /// reading one that is left behind stops the app). Object by object, not with the batch delete, so that
    /// `rollback()` covers it.
    private static func deleteEverything(in context: ModelContext) throws {
        let exercises = try context.fetch(FetchDescriptor<Exercise>())
        let days = try context.fetch(FetchDescriptor<PlanDay>())
        let planned = try context.fetch(FetchDescriptor<PlanExercise>())
        let workouts = try context.fetch(FetchDescriptor<Workout>())
        let slots = try context.fetch(FetchDescriptor<WorkoutExercise>())
        let sets = try context.fetch(FetchDescriptor<WorkoutSet>())
        let metrics = try context.fetch(FetchDescriptor<BodyMetric>())
        // Relationships are loaded before the first change too: a change made before they are can make SwiftData
        // stop the app in `rollback()` (see `PlanPicture`, which met this).
        for day in days { _ = day.exercises.count }
        for workout in workouts { _ = (workout.sets.count, workout.exercises.count) }
        for slot in slots { _ = slot.sets.count }

        sets.forEach(context.delete)
        slots.forEach(context.delete)
        workouts.forEach(context.delete)
        planned.forEach(context.delete)
        days.forEach(context.delete)
        exercises.forEach(context.delete)
        metrics.forEach(context.delete)
    }

    // MARK: Inserting

    /// Inserts a model for every row, then links it. Links are set from the side the row has them on, which is
    /// also the only side `Workout.planDay` and the links to an exercise have.
    private static func insert(_ data: BackupData, into context: ModelContext) {
        var exercises: [UUID: Exercise] = [:]
        for row in data.exercises {
            let exercise = model(row)
            context.insert(exercise)
            exercises[row.id] = exercise
        }
        var days: [UUID: PlanDay] = [:]
        for row in data.planDays {
            let day = model(row)
            context.insert(day)
            days[row.id] = day
        }
        for row in data.planExercises {
            let planned = model(row)
            context.insert(planned)
            planned.planDay = row.planDay.flatMap { days[$0] }
            planned.exercise = row.exercise.flatMap { exercises[$0] }
        }
        var workouts: [UUID: Workout] = [:]
        for row in data.workouts {
            let workout = model(row)
            context.insert(workout)
            workout.planDay = row.planDay.flatMap { days[$0] }
            workouts[row.id] = workout
        }
        var slots: [UUID: WorkoutExercise] = [:]
        for row in data.workoutExercises {
            let slot = model(row)
            context.insert(slot)
            slot.workout = row.workout.flatMap { workouts[$0] }
            slot.exercise = row.exercise.flatMap { exercises[$0] }
            slots[row.id] = slot
        }
        for row in data.workoutSets {
            let set = model(row)
            context.insert(set)
            set.workout = row.workout.flatMap { workouts[$0] }
            set.workoutExercise = row.workoutExercise.flatMap { slots[$0] }
            set.exercise = row.exercise.flatMap { exercises[$0] }
        }
        for row in data.bodyMetrics {
            context.insert(model(row))
        }
    }

    // MARK: Models

    // Each makes a row's model, with its id and every value but the links.

    private static func model(_ row: ExerciseRow) -> Exercise {
        let exercise = Exercise(
            name: row.name,
            primaryMuscles: row.primaryMuscles,
            equipment: row.equipment,
            demoVideoName: row.demoVideoName,
            formCues: row.formCues,
            isUnilateral: row.isUnilateral,
            defaultRestSeconds: row.defaultRestSeconds)
        exercise.id = row.id
        return exercise
    }

    private static func model(_ row: PlanDayRow) -> PlanDay {
        let day = PlanDay(name: row.name, sortOrder: row.sortOrder, notes: row.notes)
        day.id = row.id
        return day
    }

    private static func model(_ row: PlanExerciseRow) -> PlanExercise {
        let planned = PlanExercise(
            exercise: nil,
            sortOrder: row.sortOrder,
            targetSets: row.targetSets,
            repRangeLow: row.repRangeLow,
            repRangeHigh: row.repRangeHigh,
            restSeconds: row.restSeconds,
            notes: row.notes,
            supersetGroup: row.supersetGroup)
        planned.id = row.id
        return planned
    }

    private static func model(_ row: WorkoutRow) -> Workout {
        let workout = Workout(
            planDay: nil,
            title: row.title,
            startedAt: row.startedAt,
            finishedAt: row.finishedAt,
            durationMinutes: row.durationMinutes,
            source: row.source,
            notes: row.notes)
        workout.id = row.id
        return workout
    }

    private static func model(_ row: WorkoutExerciseRow) -> WorkoutExercise {
        let slot = WorkoutExercise(
            exercise: nil,
            sortOrder: row.sortOrder,
            targetSets: row.targetSets,
            repRangeLow: row.repRangeLow,
            repRangeHigh: row.repRangeHigh,
            restSeconds: row.restSeconds,
            notes: row.notes,
            supersetGroup: row.supersetGroup)
        slot.id = row.id
        return slot
    }

    private static func model(_ row: WorkoutSetRow) -> WorkoutSet {
        let set = WorkoutSet(
            exercise: nil,
            setIndex: row.setIndex,
            setType: row.setType,
            weightKg: row.weightKg,
            reps: row.reps,
            side: row.side,
            durationMinutes: row.durationMinutes,
            speedKmh: row.speedKmh,
            inclinePercent: row.inclinePercent,
            completedAt: row.completedAt,
            targetRestSeconds: row.targetRestSeconds,
            actualRestSeconds: row.actualRestSeconds)
        set.id = row.id
        set.rowOrder = row.rowOrder
        return set
    }

    private static func model(_ row: BodyMetricRow) -> BodyMetric {
        let metric = BodyMetric(measuredAt: row.measuredAt, weightKg: row.weightKg, waistCm: row.waistCm)
        metric.id = row.id
        return metric
    }
}
