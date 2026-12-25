import Foundation
import OSLog
import UserNotifications
import WorkoutCore

/// The Watch's own "Rest over" notification, which buzzes the wrist even with the app closed.
///
/// Also the notification center's delegate (set in `WorkoutWatchApp.init`): without one saying so,
/// the system stays silent while the app is on screen.
@MainActor
final class WatchRestNotifications: NSObject, RestAlerting {
    private static let identifier = "rest"

    /// The latest change. Each one waits for the one before it, so the last one always wins.
    private var latestChange: Task<Void, Never>?
    private var unfinishedChanges = 0

    /// True while a change hasn't reached the system yet.
    var isBusy: Bool { unfinishedChanges > 0 }

    func schedule(at date: Date, body: String) {
        change {
            await self.askPermissionIfNeeded()
            // Replaced or cancelled while the user was answering.
            guard !Task.isCancelled else { return }
            await self.replacePending(at: date, body: body)
        }
    }

    func cancel() {
        change { self.removePending() }
    }

    /// Runs `work` after the change before it, which is skipped if it hasn't started: this one replaces it.
    private func change(_ work: @escaping @MainActor () async -> Void) {
        let previous = latestChange
        previous?.cancel()
        unfinishedChanges += 1
        latestChange = Task {
            await previous?.value
            if !Task.isCancelled { await work() }
            unfinishedChanges -= 1
        }
    }

    /// The system only ever asks the user once, the first time a rest needs an alert here.
    private func askPermissionIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .notDetermined else { return }
        do {
            _ = try await center.requestAuthorization(options: [.alert, .sound])
        } catch {
            Logger.watch.error("Asking for notification permission failed: \(String(describing: error), privacy: .public)")
        }
    }

    private func replacePending(at date: Date, body: String) async {
        // Worked out only now, because answering the permission question takes time.
        let interval = date.timeIntervalSinceNow
        guard interval > 0 else {
            removePending()
            return
        }
        let content = UNMutableNotificationContent()
        content.title = "Rest over"
        content.body = body
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        do {
            // The same identifier replaces the pending one.
            try await UNUserNotificationCenter.current().add(
                UNNotificationRequest(identifier: Self.identifier, content: content, trigger: trigger)
            )
        } catch {
            Logger.watch.error("Scheduling the rest alert failed: \(String(describing: error), privacy: .public)")
        }
    }

    /// Leaves an alert that has already been shown.
    private func removePending() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.identifier])
    }
}

extension WatchRestNotifications: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
