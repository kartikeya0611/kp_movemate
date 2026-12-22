import Foundation
import WorkoutCore

/// Drives the phone rest countdown. Stub for now: Task 9 fills in the countdown, notification and persistence.
@Observable @MainActor
final class RestController {
    private(set) var timer: RestTimer?

    /// Starts (or restarts) a rest of `seconds` after the set `setID`; `label` says what comes next.
    func start(seconds: Int, setID: UUID, label: String) {}
    /// Adds or removes time (±15 s buttons).
    func adjust(by seconds: Int) {}
    /// Ends the rest now.
    func skip() {}
    /// Restores a rest that was running when the app was killed.
    func restore() {}
}
