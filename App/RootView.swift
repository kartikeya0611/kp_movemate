import OSLog
import SwiftData
import SwiftUI
import WorkoutCore

/// The app's three tabs, or `RestoreView` in their place: in a new app, which asks whether to restore a backup or start
/// new, and while the user restores one. Starting new loads Muse's bundled plan and history. After a workout, `FinishView`
/// covers the tabs.
struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(MuseConnector.self) private var museConnector: MuseConnector?
    @Environment(BackupController.self) private var backupController: BackupController?
    /// Made by `WorkoutApp`, which has already restored the rest.
    @Bindable var appState: AppState
    /// Shown only once the Import sheet has closed, so the alert isn't lost behind it.
    @State private var showingImportMessage = false
    /// Set once the first-launch work is done, or a backup restored instead. The connector and the backups start after
    /// it, so that they never see a plan that hasn't been loaded yet.
    @State private var isSetUp = false

    var body: some View {
        ZStack {
            if appState.holdsUserData {
                tabs
                    .allowsHitTesting(!appState.finishCoversTabs)
                    .accessibilityHidden(appState.finishCoversTabs)
                // Not a cover of its own: it must already be there when the workout screen slides away.
                if appState.finishCoversTabs {
                    FinishView(summary: appState.finished, done: appState.closeFinished) {
                        appState.openFinishedInHistory(in: modelContext)
                    }
                }
            } else if let backupController, !isStartingNewByItself {
                RestoreView(model: RestoreModel(
                    appState: appState, backupController: backupController, context: modelContext,
                    startNewApp: startNew, openApp: openApp))
            } else {
                // Only in UI tests that aren't about Welcome, until `setUp` has started new.
                Theme.background
                    .ignoresSafeArea()
            }
        }
        // On launch an unfinished workout only shows the Resume bar; it never opens by itself.
        .fullScreenCover(item: $appState.presentedWorkout, onDismiss: workoutClosed) { workout in
            ActiveWorkoutView(workout: workout, mode: .live)
                .environment(appState)
        }
        // Edit on a finished workout, from either tab that can show one.
        .sheet(item: $appState.editingWorkout, onDismiss: appState.openPendingImportIfAny) { workout in
            ActiveWorkoutView(workout: workout, mode: .edit)
                .environment(appState)
        }
        .sheet(item: $appState.importRequest, onDismiss: { showingImportMessage = appState.importMessage != nil }) { request in
            ImportSheet(request: request)
                .environment(appState)
        }
        .sheet(item: $appState.planEditor, onDismiss: appState.openPendingImportIfAny) { target in
            PlanEditorSheet(target: target)
                .environment(appState)
        }
        .sheet(isPresented: $appState.planChangesAreOpen, onDismiss: appState.openPendingImportIfAny) {
            PlanChangesSheet()
                .environment(appState)
                // In case SwiftUI hasn't reset it: nothing else would, and no plan could be applied any more.
                .onDisappear { appState.planChangesAreOpen = false }
        }
        .exerciseDemoSheet($appState.demo, onDismiss: appState.openPendingImportIfAny)
        .alert("Import finished", isPresented: $showingImportMessage) {
            Button("OK", role: .cancel) { appState.importMessage = nil }
        } message: {
            Text(appState.importMessage ?? "")
        }
        // A covering screen (live workout, workout edit, Import, the plan editor, the body weight form, an
        // exercise demo or Muse's plan changes) shows the alert itself.
        .workoutErrorAlert(isActive: appState.presentedWorkout == nil && appState.editingWorkout == nil
            && appState.importRequest == nil && appState.planEditor == nil
            && appState.bodyWeightForm == nil && appState.demo == nil && !appState.planChangesAreOpen)
        .environment(appState)
        // A tap on the Lock Screen card, or a .json file sent to the app from Files or the share sheet.
        .onOpenURL { url in
            if WorkoutCardLink.matches(url) {
                appState.openActiveWorkout(in: modelContext)
            } else {
                openFile(at: url)
            }
        }
        .task { setUp() }
        .onChange(of: isSetUp && appState.launch == .ready && scenePhase == .active) { _, isActive in
            if isActive {
                museConnector?.appBecameActive()
                backupController?.appBecameActive()
            } else {
                museConnector?.appLeft()
                backupController?.appLeft()
            }
        }
        .task(id: scenePhase == .active) {
            if scenePhase == .active { await finishIfTheCoverWentUnnoticed() }
        }
        // For a plan that came while a screen was open or a workout was unfinished.
        .onChange(of: mayApplyMusePlan) { _, mayApply in
            if mayApply { museConnector?.applyIfPossible() }
        }
        // Last, so the sheets and the workout cover above get them too. The tint is set here as well as in the asset
        // catalog: without it the tab bar and menus came out in the system's blue.
        .tint(Theme.accent)
        .fontWidth(.condensed)
    }

    private var tabs: some View {
        TabView(selection: $appState.selectedTab) {
            Tab("Plan", systemImage: "list.bullet.rectangle", value: AppTab.plan) {
                PlanHomeView()
            }
            Tab("History", systemImage: "clock.arrow.circlepath", value: AppTab.history) {
                HistoryView()
            }
            Tab("Progress", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.progress) {
                ProgressHomeView()
            }
        }
    }

    /// Applying a plan changes neither part of this, so it can't set itself off again.
    private var mayApplyMusePlan: Bool {
        guard let museConnector else { return false }
        return appState.isQuiet && !museConnector.isWorkoutUnfinished
    }

    /// Finishes or discards first, so a waiting file is previewed against the up-to-date store.
    private func workoutClosed() {
        appState.completePendingEnd(in: modelContext)
        museConnector?.workoutEndingIsOver()
        backupController?.workoutEndingIsOver()
        appState.openPendingImportIfAny()
    }

    /// For a cover that closed without calling `workoutClosed`, should that ever happen while the app is left: the finish
    /// screen would then stay empty. Never while the workout screen is there, and never twice, as `completePendingEnd`
    /// clears what it carries out.
    private func finishIfTheCoverWentUnnoticed() async {
        guard appState.pendingEnd != nil else { return }
        // Longer than it takes to slide away.
        guard (try? await Task.sleep(for: .seconds(1))) != nil else { return }
        guard appState.pendingEnd != nil, appState.presentedWorkout == nil, !Self.isAnythingPresented else { return }
        Logger.workout.error("The workout screen closed unnoticed")
        workoutClosed()
    }

    /// Asked of UIKit, which keeps a cover here until it has slid away completely.
    private static var isAnythingPresented: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .contains { $0.rootViewController?.presentedViewController != nil }
    }

    private func openFile(at url: URL) {
        do {
            appState.openImport(try Data(contentsOfSecurityScoped: url))
        } catch {
            appState.report(error, while: "open the file")
        }
        do {
            try InboxCleanup.removeIfInInbox(url)
        } catch {
            // The import itself is unaffected, so this is only logged.
            Logger.workout.error("Couldn't delete the Inbox copy: \(String(describing: error), privacy: .public)")
        }
    }

    /// UI tests that aren't about Welcome get the starter plan without being asked.
    private var startsNewByItself: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("-uiTestInMemory") && !arguments.contains("-uiTestWelcome")
    }

    /// Whether `setUp` is about to do that. Later, "Restore from backup" works in those tests too.
    private var isStartingNewByItself: Bool { startsNewByItself && appState.launch != .ready }

    /// Everything that comes before the app is used. For somebody who has used it already, nothing is left to do. In a new
    /// app, or after a restore that didn't finish, nothing happens until the user has chosen in `RestoreView`.
    private func setUp() {
        guard !isSetUp else { return }
        if appState.launch == .ready {
            loadStarterData()
            isSetUp = true
        } else if startsNewByItself {
            do {
                try startNew()
            } catch {
                log(error, while: "Starting new")
            }
        }
    }

    /// Throws only if nothing has changed. Once `RestoreSession.startNew` has worked the app opens, whatever else fails:
    /// it must not be called again.
    ///
    /// No `await` in here: nothing may be backed up between `startNew` and `setupFinished`.
    private func startNew() throws {
        let wasCutOff = appState.backupMemory.restoreIsUnfinished
        try appState.restoreSession(in: modelContext).startNew()
        loadStarterData()
        // The store held other data before.
        if wasCutOff { backupController?.restoreFinished() }
        openApp()
    }

    /// Shows the tabs, once the user has made their choice or gone back to the app.
    private func openApp() {
        appState.launch = .ready
        appState.isRestoring = false
        isSetUp = true
        appState.openPendingImportIfAny()
    }

    private func loadStarterData() {
        runLaunchSetup()
        do {
            try appState.restoreSession(in: modelContext).setupFinished()
        } catch {
            log(error, while: "Noting the starter data")
        }
    }

    /// Only the kind of error.
    private func log(_ error: any Error, while action: String) {
        let error = error as NSError
        let code = "\(error.domain) \(error.code)"
        Logger.backup.error("\(action, privacy: .public) failed: \(code, privacy: .public)")
    }

    /// First-launch work: seed Muse's plan, then load the bundled history. Each step is guarded by a flag and logs its
    /// own failure.
    private func runLaunchSetup() {
        // UI tests use a throwaway store, so they get throwaway flags and no personal history.
        let inMemory = ProcessInfo.processInfo.arguments.contains("-uiTestInMemory")
        let defaults = appState.importDefaults

        if let url = Bundle.main.url(forResource: "plan", withExtension: "json") {
            do {
                try LaunchSetup.seedPlanIfNeeded(context: modelContext, defaults: defaults, planData: Data(contentsOf: url))
            } catch {
                Logger.seeding.error("Seeding the plan failed: \(String(describing: error))")
            }
        } else {
            Logger.seeding.error("plan.json is missing from the app bundle")
        }
        #if DEBUG
        ManyWorkouts.addIfAsked(in: modelContext)
        #endif

        guard !inMemory else { return }
        do {
            // history.json is personal and git-ignored, so it may not be in the bundle.
            let historyData = try Bundle.main.url(forResource: "history", withExtension: "json")
                .map { try Data(contentsOf: $0) }
            try LaunchSetup.loadHistoryIfNeeded(context: modelContext, defaults: defaults, historyData: historyData)
        } catch {
            Logger.seeding.error("Loading the history failed: \(String(describing: error))")
        }
    }
}
