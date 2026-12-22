import Foundation
import SwiftData

/// A day in the training plan, such as "Pull".
@Model
public final class PlanDay {
    public var id: UUID = UUID()
    public var name: String
    public var sortOrder: Int
    public var notes: String?
    @Relationship(deleteRule: .cascade, inverse: \PlanExercise.planDay)
    public var exercises: [PlanExercise] = []

    /// The day's exercises in plan order.
    public var sortedExercises: [PlanExercise] {
        exercises.sorted { $0.sortOrder < $1.sortOrder }
    }

    public init(name: String, sortOrder: Int, notes: String?) {
        self.name = name
        self.sortOrder = sortOrder
        self.notes = notes
    }
}
