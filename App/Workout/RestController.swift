import Foundation
import OSLog
import WorkoutCore

/// Drives the phone rest countdown: the running `RestTimer`, its copy in `UserDefaults` (so a relaunch
/// mid-rest restores the bar), and the "Rest over" notification for when the phone is locked.
/// The countdown itself is drawn by `RestBar`, which asks the timer for the time left.
///
/// A rest started on the Watch is shown here too, but normally only the Watch announces its end (`AlertPolicy`).
@Observable @MainActor
final class RestController: RestHolding {
    private static let storageKey = "restTimer"
    private static let askedKey = "askedNotificationPermission"

    private(set) var timer: RestTimer?

    /// Runs after every change of the rest. Set by `WatchLink`, to pass the change on to the Watch.
    @ObservationIgnored var onChange: (() -> Void)?
    /// Whether the Watch can be told about a change right now. Set by `WatchLink`.
    @ObservationIgnored var isWatchReachable: () -> Bool = { true }

    /// True after the end of a Watch-owned rest was moved here while the Watch couldn't be told.
    /// The phone then announces the new end itself.
    @ObservationIgnored private var hasUnconfirmedTimeChange = false

    private let defaults: UserDefaults
    private let notifications: any RestNotifying

    init(defaults: UserDefaults = .standard, notifications: any RestNotifying = SystemRestNotifications()) {
        self.defaults = defaults
        self.notifications = notifications
    }

    /// Starts (or restarts) a rest of `seconds` after the set `setID`; `label` says what comes next.
    /// The rest belongs to the phone.
    func start(seconds: Int, setID: UUID, label: String) {
        guard seconds > 0 else { return }
        replace(with: RestTimer(setID: setID, startedAt: .now, seconds: seconds, nextLabel: label))
    }

    /// Adds or removes time (±15 s buttons).
    func adjust(by seconds: Int) {
        guard let current = timer else { return }
        if current.owner == .watch, !isWatchReachable() {
            hasUnconfirmedTimeChange = true
        }
        change(to: current.adding(seconds: seconds, now: .now))
    }

    /// Swaps the running rest for `newTimer`, kept exactly as given, or ends it with nil.
    func replace(with newTimer: RestTimer?) {
        hasUnconfirmedTimeChange = false
        change(to: newTimer)
    }

    /// Ends the rest now.
    func skip() {
        hasUnconfirmedTimeChange = false
        store(nil)
        notifications.cancel()
        onChange?()
    }

    /// Clears a rest that has run out, without touching its "Rest over" notification: that one is due now
    /// (or already shown), and removing it here can beat a slightly late delivery and lose it on a locked phone.
    func clearEnded() {
        guard let current = timer, current.isFinished(at: .now) else { return }
        hasUnconfirmedTimeChange = false
        store(nil)
        onChange?()
    }

    /// The Watch now hears of the current rest from `WatchLink`, so it announces its own rest again and
    /// the phone's stand-in notification goes. One that is already due is left alone.
    func watchBecameReachable() {
        hasUnconfirmedTimeChange = false
        guard let timer, timer.owner == .watch, !timer.isFinished(at: .now) else { return }
        notifications.cancel()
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

    /// Makes `newTimer` the current rest, with the notification it needs.
    private func change(to newTimer: RestTimer?) {
        let old = timer
        store(newTimer)
        updateNotification(replacing: old)
        onChange?()
    }

    /// Keeps `newTimer` in memory and for the next launch.
    private func store(_ newTimer: RestTimer?) {
        timer = newTimer
        guard let newTimer else {
            defaults.removeObject(forKey: Self.storageKey)
            return
        }
        do {
            defaults.set(try JSONEncoder().encode(newTimer), forKey: Self.storageKey)
        } catch {
            Logger.workout.error("Saving the rest timer failed: \(String(describing: error), privacy: .public)")
        }
    }

    /// Schedules the "Rest over" notification if the phone is the one to announce this rest,
    /// otherwise removes the one still pending for `old`, the rest before the change.
    private func updateNotification(replacing old: RestTimer?) {
        let now = Date.now
        let alertTime = AlertPolicy.alertTime(
            on: .phone, rest: timer, peerReachable: isWatchReachable(),
            hasUnconfirmedTimeChange: hasUnconfirmedTimeChange, now: now
        )
        if let timer, let alertTime {
            askForPermissionOnce()
            notifications.schedule(after: alertTime.timeIntervalSince(now), body: timer.alertBody)
        } else if let old, !old.isFinished(at: now) {
            // A finished rest's notification is due now, so it is left alone (see `clearEnded`).
            notifications.cancel()
        }
    }

    /// Asks the first time a rest needs a notification (not at launch), so the question makes sense to the user.
    private func askForPermissionOnce() {
        guard !defaults.bool(forKey: Self.askedKey) else { return }
        defaults.set(true, forKey: Self.askedKey)
        notifications.requestAuthorizationIfNeeded()
    }
}
