import SwiftUI
import WorkoutCore

/// One number box in a set row.
enum SetField: Hashable {
    case weight, reps, minutes, speed, incline

    /// The boxes a row shows, left to right; "Next" on the keyboard follows this order.
    static func fields(for kind: ExerciseKind) -> [SetField] {
        kind == .cardio ? [.minutes, .speed, .incline] : [.weight, .reps]
    }

    /// The heading over the box.
    var title: LocalizedStringKey {
        switch self {
        case .weight: "kg"
        case .reps: "Reps"
        case .minutes: "Min"
        case .speed: "km/h"
        case .incline: "Incl %"
        }
    }
}

/// Which box has the keyboard: a set row plus a field.
struct SetFieldFocus: Hashable {
    let setID: UUID
    let field: SetField
}
