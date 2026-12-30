import Foundation
import SwiftData

/// Reads what the Progress screens show out of the store, as plain values.
@MainActor
public enum ProgressReader {
    /// Nil when there is no such exercise (deleted) or it is cardio.
    public static func exercise(id: UUID, in context: ModelContext) throws -> ExerciseProgress? {
        var descriptor = FetchDescriptor<Exercise>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        guard let exercise = try context.fetch(descriptor).first, exercise.kind != .cardio else { return nil }
        return try progress(of: exercise, in: context)
    }

    /// The best of one exercise as the Progress screens word it: "24 kg × 10", or "24 reps" when it was
    /// never done with weight. Nil when it was never logged, is cardio, or there is no such exercise.
    public static func bestText(exerciseID: UUID, in context: ModelContext) throws -> String? {
        try exercise(id: exerciseID, in: context).flatMap(bestText)
    }

    private static func bestText(_ progress: ExerciseProgress) -> String? {
        progress.best.map(progress.resultText)
    }

    public static func overview(
        now: Date, calendar: Calendar = .current, in context: ModelContext
    ) throws -> ProgressOverview {
        var latestWeight = FetchDescriptor<BodyMetric>(sortBy: BodyWeightLog.newestFirst)
        latestWeight.fetchLimit = 1
        return ProgressOverview(
            lastWorkout: try lastWorkout(upTo: now, in: context),
            improvements: try improvements(now: now, calendar: calendar, in: context),
            weeks: try weeks(now: now, calendar: calendar, in: context),
            hasExercises: try hasExercises(in: context),
            latestWeightKg: try context.fetch(latestWeight).first?.weightKg
        )
    }

    /// Plan order, without days that have no strength exercise: they would list nothing.
    /// "Other" is last, and only there if an exercise outside the plan has a counted set.
    public static func days(in context: ModelContext) throws -> [ProgressDay] {
        let planDays = try planDays(in: context)
        var days = planDays.filter(hasStrengthExercise).map { ProgressDay(id: .planDay($0.id), name: $0.name) }
        if try outsidePlan(planDays, in: context).contains(where: { try hasCountedSet($0, in: context) }) {
            days.append(ProgressDay(id: .other, name: "Other"))
        }
        return days
    }

    /// The last finished workout's plan day if `days` has it, else the first of them.
    public static func suggestedDay(in context: ModelContext) throws -> ProgressDay.ID? {
        var descriptor = FetchDescriptor<Workout>(
            predicate: #Predicate { $0.finishedAt != nil },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        // Deleting a plan day clears this link (`PlanEditor.deleteDay`).
        if let day = try context.fetch(descriptor).first?.planDay, hasStrengthExercise(day) { return .planDay(day.id) }
        return try days(in: context).first?.id
    }

    /// Plan order ("Other": by name). Cardio left out; an exercise twice in a day is listed once.
    public static func rows(for day: ProgressDay.ID, in context: ModelContext) throws -> [ProgressRow] {
        let exercises: [Exercise]
        switch day {
        case let .planDay(id):
            var descriptor = FetchDescriptor<PlanDay>(predicate: #Predicate { $0.id == id })
            descriptor.fetchLimit = 1
            var listed: Set<UUID> = []
            exercises = try context.fetch(descriptor).first?.sortedExercises
                .compactMap(\.exercise)
                .filter { $0.kind != .cardio && listed.insert($0.id).inserted } ?? []
        case .other:
            exercises = try outsidePlan(planDays(in: context), in: context)
                .filter { try hasCountedSet($0, in: context) }
                .sorted { isBefore($0.name, $1.name) }
        }
        return try exercises.map { exercise in
            let progress = try progress(of: exercise, in: context)
            return ProgressRow(id: exercise.id, name: exercise.name, best: bestText(progress))
        }
    }

    /// The exercises whose best got better in `workout`, in workout order, judged by the workouts up to it.
    public static func records(
        of workout: Workout, in context: ModelContext
    ) throws -> [ProgressOverview.NewRecord] {
        try records(of: workout, exercises: exercises(of: workout), in: context)
    }

    /// `exercises` are the workout's own (`exercises(of:)`).
    private static func records(
        of workout: Workout, exercises: [Exercise], in context: ModelContext
    ) throws -> [ProgressOverview.NewRecord] {
        var records: [ProgressOverview.NewRecord] = []
        for exercise in exercises where exercise.kind != .cardio {
            let progress = try progress(of: exercise, in: context)
            guard let index = progress.sessions.firstIndex(where: { $0.id == workout.id }),
                  progress.sessions[index].isRecord,
                  let before = progress.best(of: progress.sessions[..<index])
            else { continue }
            let session = progress.sessions[index]
            records.append(ProgressOverview.NewRecord(
                id: exercise.id,
                name: exercise.name,
                result: progress.resultText(session),
                gain: progress.gain(from: before, to: session),
                count: progress.count(from: before, to: session)
            ))
        }
        return records
    }

    /// The exercises with a ticked row that isn't a warm-up, each once, in workout order.
    private static func exercises(of workout: Workout) -> [Exercise] {
        let done = workout.sets
            // Finishing deletes the unticked rows, which can still be listed a moment later.
            .filter { $0.isAlive && $0.isCompleted && $0.setType != .warmup }
            .sorted {
                ($0.workoutExercise?.sortOrder ?? .max, $0.rowOrder)
                    < ($1.workoutExercise?.sortOrder ?? .max, $1.rowOrder)
            }
        var seen: Set<UUID> = []
        return done.compactMap(\.exercise).filter { $0.isAlive && seen.insert($0.id).inserted }
    }

    // MARK: - The counting rule

    /// A row of a strength exercise as it counts: ticked, in a finished workout, not a warm-up, with reps.
    /// Nil when it doesn't count. The caller leaves cardio out.
    static func counted(_ set: WorkoutSet) -> (workout: Workout, value: BestSet)? {
        guard set.isCompleted, set.setType != .warmup,
              let workout = set.workout, workout.isFinished,
              let value = BestSet(weightKg: set.weightKg, reps: set.reps)
        else { return nil }
        return (workout, value)
    }

    /// The counted ones of one exercise's rows, by workout.
    private static func countedByWorkout(_ sets: [WorkoutSet]) -> [(id: UUID, date: Date, sets: [BestSet])] {
        var workouts: [UUID: (id: UUID, date: Date, sets: [BestSet])] = [:]
        for set in sets {
            guard let (workout, value) = counted(set) else { continue }
            workouts[workout.id, default: (workout.id, workout.startedAt, [])].sets.append(value)
        }
        return Array(workouts.values)
    }

    // MARK: - One exercise

    private static func progress(of exercise: Exercise, in context: ModelContext) throws -> ExerciseProgress {
        let id = exercise.id
        // Only this exercise's ticked rows; the rest of the counting rule is checked in memory.
        var descriptor = FetchDescriptor<WorkoutSet>(
            predicate: #Predicate { $0.exercise?.id == id && $0.completedAt != nil }
        )
        // Every row's workout is read; without this each one is loaded by itself.
        descriptor.relationshipKeyPathsForPrefetching = [\.workout]
        return ExerciseProgress(
            exerciseID: id, name: exercise.name, workouts: countedByWorkout(try context.fetch(descriptor))
        )
    }

    // MARK: - The tab

    private static func lastWorkout(
        upTo now: Date, in context: ModelContext
    ) throws -> ProgressOverview.LastWorkout? {
        var descriptor = FetchDescriptor<Workout>(
            predicate: #Predicate { $0.finishedAt != nil && $0.startedAt <= now },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        guard let workout = try context.fetch(descriptor).first else { return nil }

        let exercises = exercises(of: workout)
        return ProgressOverview.LastWorkout(
            title: workout.title, date: workout.startedAt, exerciseCount: exercises.count,
            records: try records(of: workout, exercises: exercises, in: context)
        )
    }

    /// The last 30 days against the 30 before. Reads nothing older than that.
    private static func improvements(
        now: Date, calendar: Calendar, in context: ModelContext
    ) throws -> [ProgressOverview.Improvement] {
        guard let middle = calendar.date(byAdding: .day, value: -30, to: now),
              let start = calendar.date(byAdding: .day, value: -60, to: now)
        else { return [] }
        var descriptor = FetchDescriptor<Workout>(
            predicate: #Predicate { $0.finishedAt != nil && $0.startedAt > start && $0.startedAt <= now }
        )
        descriptor.relationshipKeyPathsForPrefetching = [\.sets]
        let sets = try context.fetch(descriptor).flatMap(\.sets)

        var found: [(gain: Double, improvement: ProgressOverview.Improvement)] = []
        for rows in Dictionary(grouping: sets, by: { $0.exercise?.id }).values {
            guard let exercise = rows.first?.exercise, exercise.kind != .cardio else { continue }
            let progress = ExerciseProgress(
                exerciseID: exercise.id, name: exercise.name, workouts: countedByWorkout(rows)
            )
            // Judged by weight, a workout without it says nothing about either window.
            let compared = progress.sessions.filter {
                progress.measure == .totalReps || $0.bestSet.weightKg > 0
            }
            let older = compared.filter { $0.date <= middle }
            let newer = compared.filter { $0.date > middle }
            guard let old = progress.best(of: older), let new = progress.best(of: newer),
                  progress.isBetter(new, than: old)
            else { continue }
            found.append((
                relativeGain(from: older, to: newer, by: progress.measure),
                ProgressOverview.Improvement(
                    id: exercise.id, name: exercise.name, gain: progress.gain(from: old, to: new)
                )
            ))
        }
        return found
            .sorted {
                $0.gain != $1.gain ? $0.gain > $1.gain : isBefore($0.improvement.name, $1.improvement.name)
            }
            .prefix(3)
            .map(\.improvement)
    }

    /// How far the highest strength, or without weight the highest total, moved. Only used for sorting.
    private static func relativeGain(
        from older: [ExerciseProgress.Session],
        to newer: [ExerciseProgress.Session],
        by measure: ProgressMeasure
    ) -> Double {
        func highest(_ sessions: [ExerciseProgress.Session]) -> Double {
            sessions.map { measure == .weight ? $0.strength : Double($0.totalReps) }.max() ?? 0
        }
        return highest(newer) / highest(older) - 1
    }

    /// The last 8 weeks, counted without loading any workout.
    private static func weeks(
        now: Date, calendar: Calendar, in context: ModelContext
    ) throws -> [ProgressOverview.Week] {
        try (-7...0).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: 7 * offset, to: now),
                  let start = CalendarWeek.days(containing: day, calendar: calendar).first,
                  let end = calendar.date(byAdding: .day, value: 7, to: start)
            else { return nil }
            let count = try context.fetchCount(FetchDescriptor<Workout>(
                predicate: #Predicate { $0.finishedAt != nil && $0.startedAt >= start && $0.startedAt < end }
            ))
            return ProgressOverview.Week(start: start, workoutCount: count)
        }
    }

    // MARK: - All exercises

    private static func hasStrengthExercise(_ day: PlanDay) -> Bool {
        day.exercises.contains { $0.exercise.map { $0.kind != .cardio } ?? false }
    }

    /// A strength exercise in the plan, or one done outside it.
    private static func hasExercises(in context: ModelContext) throws -> Bool {
        let planDays = try planDays(in: context)
        if planDays.contains(where: hasStrengthExercise) { return true }
        return try outsidePlan(planDays, in: context).contains { try hasCountedSet($0, in: context) }
    }

    private static func planDays(in context: ModelContext) throws -> [PlanDay] {
        try context.fetch(FetchDescriptor<PlanDay>(sortBy: [SortDescriptor(\.sortOrder)]))
    }

    /// The library's strength exercises that no plan day has.
    private static func outsidePlan(_ planDays: [PlanDay], in context: ModelContext) throws -> [Exercise] {
        let planned = Set(planDays.flatMap(\.exercises).compactMap { $0.exercise?.id })
        return try context.fetch(FetchDescriptor<Exercise>())
            .filter { $0.kind != .cardio && !planned.contains($0.id) }
    }

    /// Reads a few rows at a time and stops at the first that counts. A predicate can't compare the set type,
    /// so warm-ups are passed over here.
    private static func hasCountedSet(_ exercise: Exercise, in context: ModelContext) throws -> Bool {
        let id = exercise.id
        var descriptor = FetchDescriptor<WorkoutSet>(
            predicate: #Predicate {
                $0.exercise?.id == id && $0.completedAt != nil && ($0.reps ?? 0) > 0
                    && $0.workout?.finishedAt != nil
            },
            sortBy: [SortDescriptor(\.completedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 20
        descriptor.relationshipKeyPathsForPrefetching = [\.workout]
        while true {
            let sets = try context.fetch(descriptor)
            if sets.contains(where: { counted($0) != nil }) { return true }
            if sets.count < 20 { return false }
            descriptor.fetchOffset = (descriptor.fetchOffset ?? 0) + sets.count
        }
    }

    private static func isBefore(_ name: String, _ other: String) -> Bool {
        name.localizedStandardCompare(other) == .orderedAscending
    }
}
