import Foundation
import WorkoutCore

/// How the user ended the active workout; carried out after its screen closes (see `AppState.pendingEnd`). A finished
/// workout is then shown on the finish screen.
enum PendingWorkoutEnd {
    case finish(Workout, at: Date)
    /// Chosen when nothing was ticked. If a set is ticked by the time it is carried out, the workout is finished.
    case discard(Workout)

    /// When Finish was tapped (the workout's end time), or now for a discard.
    var date: Date {
        switch self {
        case .finish(_, let date): date
        case .discard: .now
        }
    }
}
