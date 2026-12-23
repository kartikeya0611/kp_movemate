import OSLog
import SwiftData
import SwiftUI
import WorkoutCore

/// App-wide UI state shared through the environment: which workout is on screen, the selected tab,
/// the rest countdown, and the last error to show.
@Observable @MainActor
final class AppState {
    /// The workout shown full screen (the active workout), or nil when the cover is closed.
    var presentedWorkout: Workout?
    var selectedTab: AppTab = .plan
    /// A finished workout History should open (set by Finish; History opens it and clears this).
    var historyFocus: Workout?
    /// The finished workout open in the History edit sheet, or nil.
    var editingWorkout: Workout?
    let rest = AppState.makeRestController()
    /// Set to show the Import sheet; nil when it is closed.
    var importRequest: ImportRequest?
    /// The sentence shown after an import, like "Plan updated: 1 day changed", or nil.
    var importMessage: String?
    /// Where the last history import is remembered for Undo.
    let importDefaults = AppState.makeImportDefaults()
    /// The message of the error alert, or nil when no error is showing.
    var errorMessage: String?
    /// Finish or Discard chosen on the active-workout screen, carried out once that screen has closed:
    /// both delete rows the screen is showing, and a view reading a deleted model crashes.
    /// RootView calls `completePendingEnd(in:)` from the cover's `onDismiss`.
    var pendingEnd: PendingWorkoutEnd?

    /// UI tests (`-uiTestInMemory`) get throwaway storage, so they never touch the real Undo record.
    private static func makeImportDefaults() -> UserDefaults {
        guard ProcessInfo.processInfo.arguments.contains("-uiTestInMemory") else { return .standard }
        return UserDefaults(suiteName: UUID().uuidString) ?? .standard
    }

    /// UI tests (`-uiTestInMemory`) get throwaway storage and no notifications, so they never touch the real ones.
    private static func makeRestController() -> RestController {
        guard ProcessInfo.processInfo.arguments.contains("-uiTestInMemory") else { return RestController() }
        let defaults = UserDefaults(suiteName: UUID().uuidString) ?? .standard
        return RestController(defaults: defaults, notifications: SilentRestNotifications())
    }

    /// Finishes or discards the workout in `pendingEnd`, if any. A finished workout opens in History.
    func completePendingEnd(in context: ModelContext) {
        guard let end = pendingEnd else { return }
        pendingEnd = nil
        switch end {
        case .finish(let workout, _):
            do {
                try WorkoutSession.finish(workout, at: end.date, in: context)
                historyFocus = workout
                selectedTab = .history
            } catch {
                report(error, while: "finish the workout")
            }
        case .discard(let workout):
            do {
                try WorkoutSession.discard(workout, in: context)
            } catch {
                report(error, while: "discard the workout")
            }
        }
    }

    /// Logs a failed data operation and shows it in an alert. `action` reads like "tick the set".
    func report(_ error: any Error, while action: String) {
        Logger.workout.error("Couldn't \(action, privacy: .public): \(String(describing: error), privacy: .public)")
        errorMessage = "Couldn't \(action). \(error.localizedDescription)"
    }
}
