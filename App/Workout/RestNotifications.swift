import Foundation
import OSLog
import UserNotifications

/// The "rest is over" notification for when the phone is locked or the app is in the background.
/// A small seam so `RestController` doesn't talk to the system directly.
@MainActor
protocol RestNotifying: AnyObject {
    /// Asks for permission to show notifications (the system only ever prompts once).
    func requestAuthorizationIfNeeded()
    /// Replaces any pending rest notification with one that fires after `interval` seconds.
    func schedule(after interval: TimeInterval, body: String)
    /// Removes the pending rest notification.
    func cancel()
}

/// Does nothing. Used by UI tests, which never touch the real notification center.
@MainActor
final class SilentRestNotifications: RestNotifying {
    func requestAuthorizationIfNeeded() {}
    func schedule(after interval: TimeInterval, body: String) {}
    func cancel() {}
}

/// The real thing, built on `UNUserNotificationCenter`.
@MainActor
final class SystemRestNotifications: RestNotifying {
    private static let identifier = "rest"

    private var authorization: Task<Void, Never>?
    private var scheduling: Task<Void, Never>?
    /// Bumped by every schedule and cancel, so a slow `add` can tell whether it is still the latest request.
    private var generation = 0
    /// True while a notification is wanted (after a schedule, until the next cancel).
    private var isWanted = false

    func requestAuthorizationIfNeeded() {
        authorization = Task {
            let center = UNUserNotificationCenter.current()
            do {
                let settings = await center.notificationSettings()
                guard settings.authorizationStatus == .notDetermined else { return }
                _ = try await center.requestAuthorization(options: [.alert, .sound])
            } catch {
                Logger.workout.error("Asking for notification permission failed: \(String(describing: error), privacy: .public)")
            }
        }
    }

    func schedule(after interval: TimeInterval, body: String) {
        // A notification needs a trigger interval above zero.
        guard interval > 0 else {
            cancel()
            return
        }
        scheduling?.cancel()
        generation += 1
        isWanted = true
        let mine = generation
        let authorization = authorization
        scheduling = Task {
            // Wait for an unanswered permission prompt, so the request isn't added before the answer.
            await authorization?.value
            guard mine == generation else { return }

            let content = UNMutableNotificationContent()
            content.title = "Rest over"
            content.body = body
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            let request = UNNotificationRequest(identifier: Self.identifier, content: content, trigger: trigger)

            let center = UNUserNotificationCenter.current()
            do {
                // Adding a request with the same identifier replaces the pending one.
                try await center.add(request)
            } catch {
                Logger.workout.error("Scheduling the rest notification failed: \(String(describing: error), privacy: .public)")
            }
            // Superseded while the request was being added. A newer schedule replaces this request
            // under the same id, so leave it; only a cancel (nothing wanted any more) takes it back out.
            if mine != generation && !isWanted {
                center.removePendingNotificationRequests(withIdentifiers: [Self.identifier])
            }
        }
    }

    func cancel() {
        scheduling?.cancel()
        scheduling = nil
        generation += 1
        isWanted = false
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.identifier])
    }
}

/// Lets the "Rest over" notification show while the app is open (for example on the Plan tab with the
/// workout screen closed). Without a delegate saying so, iOS hides notifications from the foreground app.
/// Set as the notification center's delegate at app start (`WorkoutApp.init`).
final class ForegroundNotificationPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
