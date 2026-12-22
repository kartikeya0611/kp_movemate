import Foundation
import SwiftData

/// One exercise's slot in one workout. A copy of the plan's targets, so today-only changes never touch the plan.
@Model
public final class WorkoutExercise {
    public var id: UUID = UUID()
    public var workout: Workout?
    public var exercise: Exercise?
    public var sortOrder: Int
    public var targetSets: Int
    /// Nil for cardio.
    public var repRangeLow: Int?
    public var repRangeHigh: Int?
    public var restSeconds: Int
    public var notes: String
    public var supersetGroup: Int?
    @Relationship(deleteRule: .cascade, inverse: \WorkoutSet.workoutExercise)
    public var sets: [WorkoutSet] = []

    /// The exercise's set rows in on-screen order.
    public var sortedSets: [WorkoutSet] {
        sets.sorted { $0.rowOrder < $1.rowOrder }
    }

    public init(
        exercise: Exercise?,
        sortOrder: Int,
        targetSets: Int,
        repRangeLow: Int?,
        repRangeHigh: Int?,
        restSeconds: Int,
        notes: String,
        supersetGroup: Int? = nil
    ) {
        self.exercise = exercise
        self.sortOrder = sortOrder
        self.targetSets = targetSets
        self.repRangeLow = repRangeLow
        self.repRangeHigh = repRangeHigh
        self.restSeconds = restSeconds
        self.notes = notes
        self.supersetGroup = supersetGroup
    }
}
