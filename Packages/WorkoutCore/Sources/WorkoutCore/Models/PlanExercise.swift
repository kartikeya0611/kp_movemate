import Foundation
import SwiftData

/// An exercise as it appears in one plan day: its targets and rest.
@Model
public final class PlanExercise {
    public var id: UUID = UUID()
    public var planDay: PlanDay?
    public var exercise: Exercise?
    public var sortOrder: Int
    public var targetSets: Int
    /// Nil for cardio (for example the treadmill walk).
    public var repRangeLow: Int?
    public var repRangeHigh: Int?
    public var restSeconds: Int
    public var notes: String
    public var supersetGroup: Int?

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
