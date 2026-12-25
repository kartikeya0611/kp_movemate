import Foundation
import SwiftData

/// Editing a day's exercises and their targets. Exercises in the library are never changed or deleted,
/// and a workout already started keeps its own copy of the targets.
/// Editing keeps a day's exercises numbered 0…n−1.
extension PlanEditor {
    // MARK: Exercises

    /// Adds `exercise` at the end of `day`: 3 sets of 8–12 for strength, 1 set and no reps for cardio,
    /// with the exercise's usual rest.
    @discardableResult
    public static func addExercise(
        _ exercise: Exercise, to day: PlanDay, in context: ModelContext
    ) throws -> PlanExercise {
        let existing = day.sortedExercises
        let isCardio = exercise.kind == .cardio
        let item = PlanExercise(
            exercise: nil,
            sortOrder: existing.count,
            targetSets: isCardio ? 1 : PlanLimits.defaultSets,
            repRangeLow: isCardio ? nil : PlanLimits.defaultReps.lowerBound,
            repRangeHigh: isCardio ? nil : PlanLimits.defaultReps.upperBound,
            restSeconds: exercise.defaultRestSeconds,
            notes: ""
        )
        try saveOrRollback(in: context) {
            renumber(existing)
            context.insert(item)
            item.exercise = exercise
            item.planDay = day
        }
        return item
    }

    /// Takes one exercise out of its day, and closes the gap in the numbering.
    public static func remove(_ item: PlanExercise, in context: ModelContext) throws {
        let remaining = (item.planDay?.sortedExercises ?? []).filter { $0.id != item.id }
        try saveOrRollback(in: context) {
            context.delete(item)
            renumber(remaining)
        }
    }

    /// `items` is every exercise of the day, in the new order.
    public static func setExerciseOrder(_ items: [PlanExercise], in context: ModelContext) throws {
        try saveOrRollback(in: context) {
            renumber(items)
        }
    }

    // MARK: Targets

    public static func setSets(_ sets: Int, for item: PlanExercise, in context: ModelContext) throws {
        try saveOrRollback(in: context) {
            item.targetSets = clamp(sets, to: PlanLimits.sets)
        }
    }

    public static func setRest(seconds: Int, for item: PlanExercise, in context: ModelContext) throws {
        try saveOrRollback(in: context) {
            item.restSeconds = clamp(seconds, to: PlanLimits.restSeconds)
        }
    }

    /// Sets the bottom of the rep range, raising the top if it would end up below it.
    public static func setLowestReps(_ reps: Int, for item: PlanExercise, in context: ModelContext) throws {
        let low = clamp(reps, to: PlanLimits.reps)
        try saveOrRollback(in: context) {
            item.repRangeLow = low
            item.repRangeHigh = max(item.repRangeHigh ?? low, low)
        }
    }

    /// Sets the top of the rep range, lowering the bottom if it would end up above it.
    public static func setHighestReps(_ reps: Int, for item: PlanExercise, in context: ModelContext) throws {
        let high = clamp(reps, to: PlanLimits.reps)
        try saveOrRollback(in: context) {
            item.repRangeHigh = high
            item.repRangeLow = min(item.repRangeLow ?? high, high)
        }
    }

    /// Gives an exercise without a rep range the usual one, 8–12.
    public static func addRepRange(to item: PlanExercise, in context: ModelContext) throws {
        try saveOrRollback(in: context) {
            item.repRangeLow = PlanLimits.defaultReps.lowerBound
            item.repRangeHigh = PlanLimits.defaultReps.upperBound
        }
    }

    // MARK: Helpers

    /// The nearest value to `value` inside `range`.
    private static func clamp(_ value: Int, to range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }

    /// Numbers `items` 0…n−1 in the order given.
    private static func renumber(_ items: [PlanExercise]) {
        for (index, item) in items.enumerated() {
            item.sortOrder = index
        }
    }
}
