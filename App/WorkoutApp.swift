import OSLog
import SwiftData
import SwiftUI
import UIKit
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
    /// Keeps the Lock Screen card up to date. Nil in UI tests or when the store couldn't open.
    private let cardController: WorkoutCardController?
    /// Shares with Muse and applies its plans. Nil in previews, in UI tests that don't ask for it, or when the
    /// store couldn't open.
    private let museConnector: MuseConnector?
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
            Self.settleMusePlan(in: container.mainContext, defaults: appState.importDefaults)
            appState.rest.restore()
            appState.cardio.restore(at: .now)
            appState.cardio.follow(container.mainContext)
            cardController = inMemory ? nil : Self.makeCardController(container: container, appState: appState)
            if inMemory || !WCSession.isSupported() {
                watchLink = nil
            } else {
                let link = WatchLink(container: container, rest: appState.rest)
                link.start()
                watchLink = link
            }
            museConnector = Self.makeMuseConnector(container: container, appState: appState, inMemory: inMemory)
        } catch {
            // Never delete the store here: the user's history is in it. Show the error instead.
            Logger.seeding.error("Opening the store failed: \(String(describing: error))")
            store = .failure(error)
            watchLink = nil
            cardController = nil
            museConnector = nil
        }
    }

    /// Finishes or drops an update from Muse that was cut off when the app was last closed. Must come before
    /// anything that can change the plan: the first-launch setup, the Watch and every screen.
    private static func settleMusePlan(in context: ModelContext, defaults: UserDefaults) {
        do {
            try MusePlanUpdater.settleCutOff(in: context, memory: MuseMemory(defaults: defaults))
        } catch {
            // It stays written down, and the next plan, answer or Undo tries again.
            let error = error as NSError
            Logger.muse.error("Settling a cut-off update failed: \(error.domain, privacy: .public) \(error.code, privacy: .public)")
        }
    }

    private static func makeMuseConnector(
        container: ModelContainer, appState: AppState, inMemory: Bool
    ) -> MuseConnector? {
        let process = ProcessInfo.processInfo
        if inMemory {
            #if DEBUG
            if process.arguments.contains("-uiTestMusePlan") {
                return MuseConnector(container: container, appState: appState, fakeInbox: FakeInbox(plan: FakeInbox.change))
            }
            if process.arguments.contains("-uiTestMuseRemoval") {
                return MuseConnector(container: container, appState: appState, fakeInbox: FakeInbox(plan: FakeInbox.removal))
            }
            #endif
            return nil
        }
        // Xcode runs this `init` for previews too.
        guard process.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" else { return nil }
        return MuseConnector(container: container, appState: appState)
    }

    /// Call after the countdowns have been restored.
    private static func makeCardController(container: ModelContainer, appState: AppState) -> WorkoutCardController {
        let presenter = ActivityCardPresenter()
        let controller = WorkoutCardController(
            context: container.mainContext, rest: appState.rest, cardio: appState.cardio, presenter: presenter
        )
        presenter.onDismissed = { [weak controller] in controller?.cardWasDismissed() }
        SkipRestIntent.skip = { [weak controller] in await controller?.skipRest() }
        // The observer is never removed: the controller lives as long as the app.
        NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil
        ) { [weak controller] _ in
            MainActor.assumeIsolated { controller?.appBecameActive() }
        }
        // In a task, so it runs once the app has launched: `UIApplication.shared`, which the presenter needs,
        // doesn't exist yet in `init`.
        Task { controller.start() }
        return controller
    }

    var body: some Scene {
        WindowGroup {
            switch store {
            case .success(let container):
                RootView(appState: appState)
                    .modelContainer(container)
                    .environment(museConnector)
            case .failure(let error):
                StoreErrorView(message: String(describing: error))
            }
        }
    }
}
