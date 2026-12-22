import Foundation
import OSLog
import WorkoutCore

/// Drives the phone rest countdown: the running `RestTimer`, its copy in `UserDefaults` (so a relaunch
/// mid-rest restores the bar), and the "Rest over" notification for when the phone is locked.
/// The countdown itself is drawn by `RestBar`, which asks the timer for the time left.
@Observable @MainActor
final class RestController {
    private static let storageKey = "restTimer"
    private static let askedKey = "askedNotificationPermission"

    private(set) var timer: RestTimer?

    private let defaults: UserDefaults
    private let notifications: any RestNotifying

    init(defaults: UserDefaults = .standard, notifications: any RestNotifying = SystemRestNotifications()) {
        self.defaults = defaults
        self.notifications = notifications
    }

    /// Starts (or restarts) a rest of `seconds` after the set `setID`; `label` says what comes next.
    func start(seconds: Int, setID: UUID, label: String) {
        guard seconds > 0 else { return }
        let new = RestTimer(setID: setID, startedAt: .now, seconds: seconds, nextLabel: label)
        timer = new
        persist(new)
        // Ask the first time a rest starts (not at launch), so the question makes sense to the user.
        if !defaults.bool(forKey: Self.askedKey) {
            defaults.set(true, forKey: Self.askedKey)
            notifications.requestAuthorizationIfNeeded()
        }
        scheduleNotification(for: new)
    }

    /// Adds or removes time (±15 s buttons).
    func adjust(by seconds: Int) {
        guard let current = timer else { return }
        let moved = current.adding(seconds: seconds, now: .now)
        timer = moved
        persist(moved)
        scheduleNotification(for: moved)
    }

    /// Ends the rest now.
    func skip() {
        timer = nil
        defaults.removeObject(forKey: Self.storageKey)
        notifications.cancel()
    }

    /// Clears a rest that has run out, without touching its "Rest over" notification: that one is due now
    /// (or already shown), and removing it here can beat a slightly late delivery and lose it on a locked phone.
    func clearEnded() {
        guard let current = timer, current.isFinished(at: .now) else { return }
        timer = nil
        defaults.removeObject(forKey: Self.storageKey)
    }

    /// Restores a rest that was running when the app was killed. One that ended while the app was away is dropped.
    /// (The notification for a rest still running stays scheduled with the system.)
    func restore() {
        guard let data = defaults.data(forKey: Self.storageKey) else { return }
        do {
            let saved = try JSONDecoder().decode(RestTimer.self, from: data)
            if saved.isFinished(at: .now) {
                defaults.removeObject(forKey: Self.storageKey)
            } else {
                timer = saved
            }
        } catch {
            Logger.workout.error("Restoring the rest timer failed: \(String(describing: error), privacy: .public)")
            defaults.removeObject(forKey: Self.storageKey)
        }
    }

    // MARK: - Private

    private func persist(_ timer: RestTimer) {
        do {
            defaults.set(try JSONEncoder().encode(timer), forKey: Self.storageKey)
        } catch {
            Logger.workout.error("Saving the rest timer failed: \(String(describing: error), privacy: .public)")
        }
    }

    private func scheduleNotification(for timer: RestTimer) {
        let body = timer.nextLabel.isEmpty ? "Rest over" : "next: \(timer.nextLabel)"
        notifications.schedule(after: timer.remaining(at: .now), body: body)
    }
}
