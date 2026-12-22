import OSLog
import SwiftData
import SwiftUI
import UserNotifications
import WorkoutCore

@main
struct WorkoutApp: App {
    /// The data store, opened once at launch (upgrading an older store if needed), or the reason it couldn't open.
    private let store: Result<ModelContainer, any Error>
    /// Kept alive here: the notification center holds its delegate weakly.
    private let notificationPresenter = ForegroundNotificationPresenter()

    init() {
        // Must be set before launch finishes, so a rest ending while the app is open still shows its banner.
        UNUserNotificationCenter.current().delegate = notificationPresenter
        // UI tests pass -uiTestInMemory so they never touch the real store.
        let inMemory = ProcessInfo.processInfo.arguments.contains("-uiTestInMemory")
        do {
            store = .success(try WorkoutStore.makeContainer(inMemory: inMemory))
        } catch {
            // Never delete the store here: the user's history is in it. Show the error instead.
            Logger.seeding.error("Opening the store failed: \(String(describing: error))")
            store = .failure(error)
        }
    }

    var body: some Scene {
        WindowGroup {
            switch store {
            case .success(let container):
                RootView()
                    .modelContainer(container)
            case .failure(let error):
                StoreErrorView(message: String(describing: error))
            }
        }
    }
}
