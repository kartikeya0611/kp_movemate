import OSLog
import SwiftData
import SwiftUI
import UserNotifications
import WatchConnectivity
import WorkoutCore

@main
struct WorkoutApp: App {
    /// The data store, opened once at launch (upgrading an older store if needed), or the reason it couldn't open.
    private let store: Result<ModelContainer, any Error>
    /// Made here and not in a view, like `watchLink`: a message from the Watch can launch the app in the
    /// background with no screen, and the rest must be ready then too.
    private let appState = AppState()
    /// The connection to the Watch. Nil in UI tests, on a device that has none, or when the store couldn't open.
    private let watchLink: WatchLink?
    /// Kept alive here: the notification center holds its delegate weakly.
    private let notificationPresenter = ForegroundNotificationPresenter()

    init() {
        // Must be set before launch finishes, so a rest ending while the app is open still shows its banner.
        UNUserNotificationCenter.current().delegate = notificationPresenter
        // UI tests pass -uiTestInMemory so they never touch the real store.
        let inMemory = ProcessInfo.processInfo.arguments.contains("-uiTestInMemory")
        do {
            let container = try WorkoutStore.makeContainer(inMemory: inMemory)
            store = .success(container)
            appState.rest.restore()
            if inMemory || !WCSession.isSupported() {
                watchLink = nil
            } else {
                let link = WatchLink(container: container, rest: appState.rest)
                link.start()
                watchLink = link
            }
        } catch {
            // Never delete the store here: the user's history is in it. Show the error instead.
            Logger.seeding.error("Opening the store failed: \(String(describing: error))")
            store = .failure(error)
            watchLink = nil
        }
    }

    var body: some Scene {
        WindowGroup {
            switch store {
            case .success(let container):
                RootView(appState: appState)
                    .modelContainer(container)
            case .failure(let error):
                StoreErrorView(message: String(describing: error))
            }
        }
    }
}
