import SwiftUI
import UserNotifications
import WorkoutCore

@main
struct WorkoutWatchApp: App {
    @Environment(\.scenePhase) private var scenePhase
    /// Made here and not in a view, like the two below: the system can launch the app in the background,
    /// with no screen, to deliver a snapshot.
    private let store: WatchStore
    /// The phone and the "Rest over" alert. Nil with a sample workout, which uses neither.
    private let connection: WatchConnection?
    private let alerts: WatchRestNotifications?

    init() {
        if let sample = SampleStart.requested {
            store = SampleWorkout.makeStore(sample)
            connection = nil
            alerts = nil
            return
        }
        let connection = WatchConnection()
        let alerts = WatchRestNotifications()
        // Must be set before launch finishes.
        UNUserNotificationCenter.current().delegate = alerts
        store = WatchStore(
            fileURL: .applicationSupportDirectory.appending(path: "watch.json"), sender: connection, alerts: alerts
        )
        connection.start(store: store)
        self.connection = connection
        self.alerts = alerts
    }

    var body: some Scene {
        WindowGroup {
            WatchRootView(store: store)
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active {
                connection?.sceneBecameActive()
            } else {
                // The app may be suspended before the usual delay is over.
                store.flushEdits(now: .now)
            }
        }
        .backgroundTask(.watchConnectivity) {
            await finishBackgroundDeliveries()
        }
    }

    private func finishBackgroundDeliveries() async {
        guard let connection, let alerts else { return }
        await connection.finishDeliveries(alerts: alerts)
    }
}
