import Foundation
import SwiftData

/// Changing a workout's exercises and set rows, used both during a workout and in History edit mode.
/// Only the workout changes; the plan is never touched. Every function saves straight away.
///
/// `completedAt` (edit mode): History passes the workout's `startedAt` so new rows are created ticked,
/// because a finished workout must never hold unticked rows. During a workout it stays nil.
extension WorkoutSession {
    /// Adds `exercise` as the last exercise of `workout`: 3 sets (1 for cardio), the exercise's default rest,
    /// no rep range, rows prefilled from history.
    @discardableResult
    public static func addExercise(
        _ exercise: Exercise,
        to workout: Workout,
        completedAt: Date? = nil,
        in context: ModelContext
    ) throws -> WorkoutExercise {
        let sortOrder = (workout.exercises.map(\.sortOrder).max() ?? -1) + 1
        let item = WorkoutExercise(
            exercise: exercise,
            sortOrder: sortOrder,
            targetSets: exercise.kind == .cardio ? 1 : 3,
            repRangeLow: nil,
            repRangeHigh: nil,
            restSeconds: exercise.defaultRestSeconds,
            notes: ""
        )
        context.insert(item)
        item.workout = workout

        try makeSets(count: item.targetSets, for: item, completedAt: completedAt, in: context)
        try context.save()
        return item
    }

    /// Adds one working set at the end of `item` (an L+R pair for a unilateral exercise).
    /// Each new row copies the values of the last working row of the same side if that row has values
    /// (reps, or minutes for cardio); otherwise it is prefilled from history.
    public static func addSet(
        to item: WorkoutExercise,
        completedAt: Date? = nil,
        in context: ModelContext
    ) throws {
        let rows = item.sortedSets
        let working = rows.filter { $0.setType != .warmup }
        let setIndex = (working.map(\.setIndex).max() ?? -1) + 1
        let rowOrder = (rows.map(\.rowOrder).max() ?? -1) + 1

        // History is only needed when some side has no working row to copy from.
        let sides: [Side?] = isPerSide(item.exercise) ? [.left, .right] : [nil]
        let sources = sides.map { side in working.last { $0.side == side }.flatMap { hasValues($0) ? $0 : nil } }
        let previous = sources.contains { $0 == nil }
            ? try item.exercise.map { try Prefill.previousSets(for: $0, before: historyCutoff(item), in: context) } ?? []
            : []

        let newRows = makeRows(for: item, setIndex: setIndex, rowOrder: rowOrder, previous: previous, in: context)
        for (row, source) in zip(newRows, sources) {
            if let source {
                row.weightKg = source.weightKg
                row.reps = source.reps
                row.durationMinutes = source.durationMinutes
                row.speedKmh = source.speedKmh
                row.inclinePercent = source.inclinePercent
            }
            row.completedAt = completedAt
        }
        try context.save()
    }

    /// Swaps today's exercise in `item` for `exercise` (the plan is not touched). Keeps the number of
    /// working sets (at least 1) and the position; deletes ALL rows, ticked ones too, and creates fresh
    /// prefilled normal rows (L/R pairs if `exercise` is unilateral) with the new exercise's default rest,
    /// and clears the rep range and notes (they described the old exercise).
    /// The UI should confirm before replacing an exercise that has ticked rows.
    public static func replaceExercise(
        _ item: WorkoutExercise,
        with exercise: Exercise,
        completedAt: Date? = nil,
        in context: ModelContext
    ) throws {
        let workingIndexes = Set(item.sets.filter { $0.setType != .warmup }.map(\.setIndex))
        let count = max(1, workingIndexes.count)
        // Everything that can throw happens before the old rows are deleted, so a failure changes nothing.
        let previous = try Prefill.previousSets(for: exercise, before: historyCutoff(item), in: context)

        let oldRows = item.sets
        item.sets = []
        for row in oldRows {
            context.delete(row)
        }

        item.exercise = exercise
        item.restSeconds = exercise.defaultRestSeconds
        item.targetSets = count
        // The rep range and notes described the old exercise.
        item.repRangeLow = nil
        item.repRangeHigh = nil
        item.notes = ""
        makeSets(count: count, for: item, completedAt: completedAt, previous: previous, in: context)
        try context.save()
    }

    /// Deletes `item` with its rows and closes the gap in the workout's `sortOrder` (0…n−1).
    public static func remove(_ item: WorkoutExercise, in context: ModelContext) throws {
        let remaining = item.workout?.sortedExercises.filter { $0 !== item } ?? []
        context.delete(item)
        for (index, other) in remaining.enumerated() {
            other.sortOrder = index
        }
        try context.save()
    }

    /// Swaps `item` with the exercise `offset` places away (−1 up, +1 down). Does nothing past either end.
    public static func move(_ item: WorkoutExercise, by offset: Int, in context: ModelContext) throws {
        try move(item, by: offset, skipping: { _ in false }, in: context)
    }

    /// Swaps `item` with its nearest neighbour in the direction of `offset` (−1 up, +1 down) that `skipping`
    /// doesn't exclude. The live workout skips finished (folded) exercises, which sit elsewhere on screen,
    /// so Move Up/Down always visibly moves the exercise among the unfinished ones. No neighbour: no change.
    public static func move(
        _ item: WorkoutExercise,
        by offset: Int,
        skipping: (WorkoutExercise) -> Bool,
        in context: ModelContext
    ) throws {
        guard offset != 0,
              let items = item.workout?.sortedExercises,
              let index = items.firstIndex(where: { $0 === item })
        else { return }

        let step = offset > 0 ? 1 : -1
        var candidate = index + step
        while items.indices.contains(candidate), skipping(items[candidate]) {
            candidate += step
        }
        guard items.indices.contains(candidate) else { return }

        let other = items[candidate]
        (item.sortOrder, other.sortOrder) = (other.sortOrder, item.sortOrder)
        try context.save()
    }

    /// Changes the type of `set` (and its L/R partner), then renumbers the exercise's rows.
    public static func setType(_ type: SetType, for set: WorkoutSet, in context: ModelContext) throws {
        let partner = partner(of: set)
        set.setType = type
        partner?.setType = type
        if let item = set.workoutExercise {
            renumber(item)
        }
        try context.save()
    }

    /// Deletes `set` (and its L/R partner), then renumbers the exercise's remaining rows.
    public static func deleteSet(_ set: WorkoutSet, in context: ModelContext) throws {
        let doomed = [set] + [partner(of: set)].compactMap { $0 }
        let item = set.workoutExercise
        for row in doomed {
            context.delete(row)
        }
        if let item {
            renumber(rows: item.sortedSets.filter { row in !doomed.contains { $0 === row } })
        }
        try context.save()
    }

    /// Renumbers `item`'s rows in row order. Working rows (normal and drop) get set indexes 0, 1, 2…;
    /// warm-ups are counted separately from 0. A right row straight after a left row of the same kind
    /// shares its index. `rowOrder` is compacted to 0…n−1. Does not save.
    public static func renumber(_ item: WorkoutExercise) {
        renumber(rows: item.sortedSets.filter { !$0.isDeleted })
    }

    // MARK: - Helpers

    /// True when a row holds something worth copying: reps (strength) or minutes (cardio).
    private static func hasValues(_ row: WorkoutSet) -> Bool {
        row.reps != nil || row.durationMinutes != nil
    }

    private static func renumber(rows: [WorkoutSet]) {
        var nextWorking = 0
        var nextWarmup = 0
        var previous: WorkoutSet?
        for (order, row) in rows.enumerated() {
            row.rowOrder = order
            let isWarmup = row.setType == .warmup
            if row.side == .right, let previous, previous.side == .left,
               (previous.setType == .warmup) == isWarmup {
                row.setIndex = previous.setIndex
            } else if isWarmup {
                row.setIndex = nextWarmup
                nextWarmup += 1
            } else {
                row.setIndex = nextWorking
                nextWorking += 1
            }
            previous = row
        }
    }

    /// Fills an `item` that has no rows with `count` sets (0…count−1) of prefilled normal rows. Does not save.
    private static func makeSets(
        count: Int, for item: WorkoutExercise, completedAt: Date?, in context: ModelContext
    ) throws {
        let previous = try item.exercise.map {
            try Prefill.previousSets(for: $0, before: historyCutoff(item), in: context)
        } ?? []
        makeSets(count: count, for: item, completedAt: completedAt, previous: previous, in: context)
    }

    /// `makeSets` with history already fetched (`Prefill.previousSets`). Cannot fail; does not save.
    private static func makeSets(
        count: Int, for item: WorkoutExercise, completedAt: Date?, previous: [WorkoutSet], in context: ModelContext
    ) {
        var rowOrder = 0
        for setIndex in 0..<count {
            let rows = makeRows(for: item, setIndex: setIndex, rowOrder: rowOrder, previous: previous, in: context)
            for row in rows {
                row.completedAt = completedAt
            }
            rowOrder += rows.count
        }
    }

    /// Editing a finished workout prefills from sessions that started before it; the live workout uses all history.
    private static func historyCutoff(_ item: WorkoutExercise) -> Date? {
        guard let workout = item.workout, workout.isFinished else { return nil }
        return workout.startedAt
    }

    /// Moves a finished workout to `newStart`, keeping its duration, and shifts every set's
    /// `completedAt` by the same amount. Saves.
    public static func setStart(_ workout: Workout, to newStart: Date, in context: ModelContext) throws {
        let delta = newStart.timeIntervalSince(workout.startedAt)
        guard delta != 0 else { return }
        for set in workout.sets {
            set.completedAt = set.completedAt?.addingTimeInterval(delta)
        }
        workout.finishedAt = workout.finishedAt?.addingTimeInterval(delta)
        workout.startedAt = newStart
        try context.save()
    }

    /// Sets a finished workout's duration: `finishedAt = startedAt + minutes`, and `durationMinutes`. Saves.
    public static func setDuration(_ workout: Workout, minutes: Int, in context: ModelContext) throws {
        let minutes = max(0, minutes)
        workout.finishedAt = workout.startedAt.addingTimeInterval(TimeInterval(minutes * 60))
        workout.durationMinutes = minutes
        try context.save()
    }

    /// The other row of an L/R pair: opposite side, same set index, same kind (warm-up or working), same exercise slot.
    private static func partner(of set: WorkoutSet) -> WorkoutSet? {
        guard let side = set.side, let item = set.workoutExercise else { return nil }
        let otherSide: Side = side == .left ? .right : .left
        let isWarmup = set.setType == .warmup
        return item.sets.first {
            $0 !== set && $0.side == otherSide && $0.setIndex == set.setIndex
                && ($0.setType == .warmup) == isWarmup
        }
    }
}
