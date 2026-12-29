import Foundation
import SwiftData

public enum WorkoutSessionError: Error, Equatable {
    /// Another workout is still unfinished; resume or discard it first.
    case alreadyInProgress
    /// Finish needs at least one ticked set.
    case nothingLogged
    /// A row needs its reps (strength) or minutes (cardio) before it can be ticked.
    case missingValues
}

/// The life of the active workout: start, tick sets, finish or discard.
/// Every function that changes data saves the context straight away, so nothing is lost if the app is killed.
@MainActor
public enum WorkoutSession {
    /// Rest longer than this (15 minutes) is not recorded as rest.
    static let maxRecordedRestSeconds = 900

    /// The workout in progress, if any (there is at most one).
    public static func unfinished(in context: ModelContext) throws -> Workout? {
        var descriptor = FetchDescriptor<Workout>(
            predicate: #Predicate { $0.finishedAt == nil },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// Starts a workout from a plan day: copies each plan exercise's targets into a `WorkoutExercise`
    /// (so today-only changes never touch the plan) and creates prefilled, unticked set rows.
    @discardableResult
    public static func start(day: PlanDay, at date: Date, in context: ModelContext) throws -> Workout {
        guard try unfinished(in: context) == nil else { throw WorkoutSessionError.alreadyInProgress }

        let workout = Workout(planDay: day, title: day.name, startedAt: date, source: .app)
        context.insert(workout)

        for planItem in day.sortedExercises {
            let item = WorkoutExercise(
                exercise: planItem.exercise,
                sortOrder: planItem.sortOrder,
                targetSets: planItem.targetSets,
                repRangeLow: planItem.repRangeLow,
                repRangeHigh: planItem.repRangeHigh,
                restSeconds: planItem.restSeconds,
                notes: planItem.notes,
                supersetGroup: planItem.supersetGroup
            )
            context.insert(item)
            item.workout = workout

            // History is looked up once per exercise, not once per row.
            let previous = try planItem.exercise.map { try Prefill.previousSets(for: $0, in: context) } ?? []
            var rowOrder = 0
            for setIndex in 0..<planItem.targetSets {
                let rows = makeRows(for: item, setIndex: setIndex, rowOrder: rowOrder, previous: previous, in: context)
                rowOrder += rows.count
            }
        }

        try context.save()
        return workout
    }

    /// Starts an ad-hoc workout with no plan day and no exercises.
    @discardableResult
    public static func startEmpty(at date: Date, in context: ModelContext) throws -> Workout {
        guard try unfinished(in: context) == nil else { throw WorkoutSessionError.alreadyInProgress }
        let workout = Workout(planDay: nil, title: "Workout", startedAt: date, source: .app)
        context.insert(workout)
        try context.save()
        return workout
    }

    /// Adds the row(s) for one set of `item`: left and right rows for a unilateral strength exercise, otherwise one.
    /// Rows are prefilled from history, unticked, and take `rowOrder`, `rowOrder + 1`, … in creation order.
    @discardableResult
    public static func makeRows(
        for item: WorkoutExercise,
        setIndex: Int,
        setType: SetType = .normal,
        rowOrder: Int,
        in context: ModelContext
    ) throws -> [WorkoutSet] {
        let previous = try item.exercise.map { try Prefill.previousSets(for: $0, in: context) } ?? []
        let rows = makeRows(
            for: item, setIndex: setIndex, setType: setType, rowOrder: rowOrder, previous: previous, in: context
        )
        try context.save()
        return rows
    }

    /// `makeRows` with history already fetched (`Prefill.previousSets`). Does not save.
    static func makeRows(
        for item: WorkoutExercise,
        setIndex: Int,
        setType: SetType = .normal,
        rowOrder: Int,
        previous: [WorkoutSet],
        in context: ModelContext
    ) -> [WorkoutSet] {
        let exercise = item.exercise
        let sides: [Side?] = isPerSide(exercise) ? [.left, .right] : [nil]

        return sides.enumerated().map { offset, side in
            let values = Prefill.values(setIndex: setIndex, side: side, setType: setType, from: previous)
            let row = WorkoutSet(
                exercise: exercise,
                setIndex: setIndex,
                setType: setType,
                weightKg: values.weightKg,
                reps: values.reps,
                side: side,
                durationMinutes: values.durationMinutes,
                speedKmh: values.speedKmh,
                inclinePercent: values.inclinePercent,
                targetRestSeconds: item.restSeconds
            )
            row.rowOrder = rowOrder + offset
            context.insert(row)
            row.workoutExercise = item
            row.workout = item.workout
            return row
        }
    }

    /// Marks `set` done at `date` and records the actual rest on the previously ticked set.
    /// Returns the rest to count down (see `RestRules`), or nil when no rest starts.
    /// Throws `.missingValues` (changing nothing) when `canTick(set)` is false.
    @discardableResult
    public static func tick(_ set: WorkoutSet, at date: Date, in context: ModelContext) throws -> Int? {
        try markTicked(set, at: date)
        try context.save()
        return RestRules.restSeconds(afterTicking: set)
    }

    /// Logs a cardio row: `minutes` done, ticked at `date`. Cardio starts no rest.
    /// Throws `.missingValues` (changing nothing) when the row can't be ticked even with `minutes`.
    public static func tickCardio(_ set: WorkoutSet, minutes: Double, at date: Date, in context: ModelContext) throws {
        var values = set.values
        values.durationMinutes = minutes
        guard values.canTick(as: set.exercise?.kind ?? .strength) else { throw WorkoutSessionError.missingValues }
        set.durationMinutes = minutes
        try tick(set, at: date, in: context)
    }

    /// `tick` without the save, for changes that are saved together.
    ///
    /// A tick from the Watch can arrive late, between ticks already saved, or move an earlier tick back.
    /// The sets on both sides then get their actual rest corrected too.
    static func markTicked(_ set: WorkoutSet, at date: Date) throws {
        guard canTick(set) else { throw WorkoutSessionError.missingValues }
        let oldPrevious = set.completedAt.flatMap { previousTicked(before: $0, for: set) }
        set.completedAt = date
        if let oldPrevious {
            recordRest(on: oldPrevious, until: nextTicked(after: oldPrevious))
        }
        if let previous = previousTicked(before: date, for: set) {
            recordRest(on: previous, until: set)
        }
        recordRest(on: set, until: nextTicked(after: set))
    }

    /// True when the row holds enough to be logged: reps for strength (no weight = bodyweight),
    /// minutes for cardio. A blank ticked row would hide real history from prefill.
    nonisolated public static func canTick(_ set: WorkoutSet) -> Bool {
        set.values.canTick(as: set.exercise?.kind ?? .strength)
    }

    /// Marks `set` not done again and forgets its recorded rest.
    public static func untick(_ set: WorkoutSet, in context: ModelContext) throws {
        set.completedAt = nil
        set.actualRestSeconds = nil
        try context.save()
    }

    /// A workout finished more than this (60 minutes) after its last ticked set was forgotten:
    /// it ends at that last tick instead.
    static let forgottenFinishSeconds: TimeInterval = 60 * 60

    /// Ends the workout: deletes unticked rows and exercises left with no sets, then sets `finishedAt`
    /// and `durationMinutes` (rounded). Throws `.nothingLogged` (changing nothing) if no set is ticked.
    ///
    /// `finishedAt` is `date`, unless the last ticked set is more than 60 minutes older (a workout left
    /// unfinished and finished the next day): then the workout ends at that last tick, so its duration
    /// isn't stretched over the gap.
    public static func finish(_ workout: Workout, at date: Date, in context: ModelContext) throws {
        let lastTick = workout.sets.compactMap(\.completedAt).max()
        guard let lastTick else { throw WorkoutSessionError.nothingLogged }
        let finishedAt = date.timeIntervalSince(lastTick) > forgottenFinishSeconds ? lastTick : date

        for set in workout.sets where !set.isCompleted {
            context.delete(set)
        }
        for item in workout.exercises where !item.sets.contains(where: \.isCompleted) {
            context.delete(item)
        }
        setEnd(of: workout, to: finishedAt)
        try context.save()
    }

    /// Sets `finishedAt` and the `durationMinutes` that follow from it (rounded). Does not save.
    static func setEnd(of workout: Workout, to date: Date) {
        workout.finishedAt = date
        let minutes = date.timeIntervalSince(workout.startedAt) / 60
        workout.durationMinutes = Int(minutes.rounded(.toNearestOrAwayFromZero))
    }

    /// Deletes the workout with all its exercises and sets.
    public static func discard(_ workout: Workout, in context: ModelContext) throws {
        context.delete(workout)
        try context.save()
    }

    /// Finishes the workout, or deletes it if no set is ticked. Returns true if it was finished.
    ///
    /// For a discard that rests on there being nothing to lose. It looks for ticked sets now, because some may have
    /// arrived from the Watch since the user was told there were none.
    @discardableResult
    public static func finishOrDiscard(_ workout: Workout, at date: Date, in context: ModelContext) throws -> Bool {
        do {
            try finish(workout, at: date, in: context)
            return true
        } catch WorkoutSessionError.nothingLogged {
            try discard(workout, in: context)
            return false
        }
    }

    // MARK: - Helpers

    /// True when the exercise logs left and right rows (unilateral strength).
    static func isPerSide(_ exercise: Exercise?) -> Bool {
        exercise.map { $0.isUnilateral && $0.kind != .cardio } ?? false
    }

    /// The workout's set ticked most recently before `date`, other than `set`.
    private static func previousTicked(before date: Date, for set: WorkoutSet) -> WorkoutSet? {
        let candidates = (set.workout?.sets ?? []).filter { other in
            guard other !== set, let completedAt = other.completedAt else { return false }
            return completedAt <= date
        }
        return candidates.max { ($0.completedAt ?? .distantPast) < ($1.completedAt ?? .distantPast) }
    }

    /// The workout's first set ticked after `set` was, if any.
    private static func nextTicked(after set: WorkoutSet) -> WorkoutSet? {
        guard let date = set.completedAt else { return nil }
        let candidates = (set.workout?.sets ?? []).filter { ($0.completedAt ?? .distantPast) > date }
        return candidates.min { ($0.completedAt ?? .distantFuture) < ($1.completedAt ?? .distantFuture) }
    }

    /// Records the time from ticking `set` to ticking `next` as the rest after `set`. Records none when there is
    /// no next set, when the gap is too long, or between the left and right row of a pair (that gap is not rest).
    private static func recordRest(on set: WorkoutSet, until next: WorkoutSet?) {
        guard let next, let start = set.completedAt, let end = next.completedAt, !isLeftPartner(set, of: next) else {
            set.actualRestSeconds = nil
            return
        }
        let seconds = Int(end.timeIntervalSince(start).rounded())
        set.actualRestSeconds = seconds <= maxRecordedRestSeconds ? seconds : nil
    }

    private static func isLeftPartner(_ other: WorkoutSet, of set: WorkoutSet) -> Bool {
        set.side == .right
            && other.side == .left
            && other.setIndex == set.setIndex
            && other.setType == set.setType
            && other.workoutExercise === set.workoutExercise
    }
}
