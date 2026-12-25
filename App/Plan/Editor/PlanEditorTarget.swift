import WorkoutCore

/// What the plan editor sheet opens on: the whole plan, or one day.
enum PlanEditorTarget: Identifiable {
    case plan
    case day(PlanDay)

    enum ID: Hashable {
        case plan
        case day(ObjectIdentifier)
    }

    /// Uses the day object itself rather than its stored `id`, because SwiftUI can ask again after the day
    /// has been deleted, and reading a deleted model can crash.
    var id: ID {
        switch self {
        case .plan: .plan
        case .day(let day): .day(ObjectIdentifier(day))
        }
    }
}
