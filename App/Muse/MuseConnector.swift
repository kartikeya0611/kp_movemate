import Foundation
import Observation
import OSLog
import SwiftData
import UIKit
import WorkoutCore

/// Connects the app to the inbox: runs the timers, syncs, applies plans from Muse, and tells the screens about
/// it. The rules are in WorkoutCore (`MuseSchedule`, `MuseSync`, `MusePlanUpdater`, `MuseMemory`).
///
/// Made in `WorkoutApp.init` and lives as long as the app. No failure here ever shows an alert.
@Observable @MainActor
final class MuseConnector {
    typealias State = MuseConnectionState

    /// Changes closer together than this are sent in one sync.
    private static let changeDelay = Duration.seconds(3)
    private static let retryDelay = Duration.seconds(60)

    // Copies of what `MuseMemory` holds, because screens can't observe that. See `refresh`.
    private(set) var state = State.notSetUp
    private(set) var update: MusePlanUpdate?
    private(set) var removalQuestion: RemovalQuestion?
    private(set) var problem: PlanProblem?
    private(set) var lineIsSeen = false
    private(set) var lastSentAt: Date?
    private(set) var sendingProblem: SendingProblem?
    /// The connected inbox's address. The key is never kept here.
    private(set) var inboxURL: URL?
    private var hasWaitingPlans = false

    /// Whether a workout is unfinished, as of the last save.
    private(set) var isWorkoutUnfinished = false
    /// True when a plan is here and an unfinished workout holds it back.
    var isWaitingForWorkout: Bool { state == .on && hasWaitingPlans && isWorkoutUnfinished }
    /// True while `connect` tries an inbox.
    var isConnecting: Bool { sync.isConnecting }

    /// The line on the Plan tab, if there is something to say.
    var notice: MuseNotice? {
        MuseNotice(
            isWaitingForWorkout: isWaitingForWorkout, removalQuestion: removalQuestion, problem: problem,
            update: update, isSeen: lineIsSeen)
    }

    private let context: ModelContext
    private let appState: AppState
    private let memory: MuseMemory
    private let sync: MuseSync
    /// Nil with the fake inbox, which has no address to keep.
    private let keychain: InboxKeychain?
    private let makeTransport: (InboxAddress) -> any InboxTransport

    /// True until the Keychain could be read.
    private var addressIsUnread = true
    private var schedule = MuseSchedule()
    /// The sync waiting for `changeDelay` to pass, if any.
    private var pendingChange: Task<Void, Never>?
    /// The next try after a failed sync, if any.
    private var pendingRetry: Task<Void, Never>?
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid

    private init(
        container: ModelContainer, appState: AppState, keychain: InboxKeychain?,
        makeTransport: @escaping (InboxAddress) -> any InboxTransport
    ) {
        context = container.mainContext
        self.appState = appState
        self.keychain = keychain
        self.makeTransport = makeTransport
        // The same storage as pasted imports, which clear the last update.
        memory = MuseMemory(defaults: appState.importDefaults)
        sync = MuseSync(exporter: MuseExporter(modelContainer: container), memory: memory)
    }

    /// The real connector: takes up the connection saved in the Keychain, if there is one.
    convenience init(container: ModelContainer, appState: AppState) {
        self.init(
            container: container, appState: appState, keychain: InboxKeychain(),
            makeTransport: URLSessionInboxTransport.init)
        loadAddress()
        start()
    }

    #if DEBUG
    /// For UI tests: already connected to `fakeInbox`.
    convenience init(container: ModelContainer, appState: AppState, fakeInbox: FakeInbox) {
        self.init(container: container, appState: appState, keychain: nil, makeTransport: { _ in fakeInbox })
        addressIsUnread = false
        memory.wasConnected = true
        sync.transport = fakeInbox
        inboxURL = URL(string: "https://inbox.example")
        sync.setOn(true)
        start()
    }
    #endif

    private func start() {
        // No queue, so this runs inside `save`. The main context saves on the main actor. The observer is never
        // removed: the connector lives as long as the app.
        NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: context, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?.storeChanged() }
        }
        checkForUnfinishedWorkout()
        refresh()
    }

    /// Reads the saved address. One left over from before the app was deleted is deleted instead.
    /// If the Keychain can't be read, nothing is deleted and becoming active tries again. Not while connecting,
    /// which setting the transport would stop: `connect` does this afterwards if it failed.
    private func loadAddress() {
        guard addressIsUnread, !sync.isConnecting, let keychain else { return }
        do {
            let address = try keychain.load()
            addressIsUnread = false
            if memory.connectionState(hasSavedAddress: address != nil).deleteSavedAddress {
                try keychain.delete()
            } else if let address {
                sync.transport = makeTransport(address)
                inboxURL = address.url
            }
        } catch {
            log(error)
        }
    }

    private func save(_ address: InboxAddress) throws {
        do {
            try keychain?.save(address)
        } catch let error as InboxKeychain.KeychainError {
            log(error)
            throw error
        }
    }

    // MARK: - The user's choices

    /// Tries the inbox with a complete sync, and uses it from then on only if that worked.
    /// Otherwise the earlier connection, if any, goes on. Returns what went wrong, or nil.
    func connect(_ address: InboxAddress) async -> SendingProblem? {
        schedule.syncStarted()
        let problem = await sync.connect(to: makeTransport(address)) { try save(address) }
        if problem == nil {
            addressIsUnread = false
            inboxURL = address.url
        } else {
            loadAddress()
        }
        syncEnded()
        if problem == nil {
            // For what was saved while connecting.
            syncSoon()
        } else if schedule.isActive, memory.sendsChanges {
            // The attempt abandoned the earlier inbox's sync and its waiting plans.
            startSync(.opened)
        }
        return problem
    }

    /// Off: no request and no plan applied until it is on again. Everything is kept.
    func setOn(_ on: Bool) {
        guard state != .notSetUp else { return }
        sync.setOn(on)
        refresh()
        if on {
            startSync(.opened)
        } else {
            schedule.switchedOff()
            pendingChange?.cancel()
            pendingRetry?.cancel()
        }
    }

    /// Answers "Muse suggests removing …".
    func answerRemoval(remove: Bool) throws {
        defer { refresh() }
        try MusePlanUpdater.answerRemoval(remove: remove, in: context, memory: memory)
        syncSoon()
    }

    /// Puts the plan back as it was before the last update.
    func undo() throws {
        defer { refresh() }
        try MusePlanUpdater.undo(in: context, memory: memory)
        syncSoon()
    }

    /// Whether Undo would also lose changes the user made since the last update.
    /// True if that can't be read, as one warning too many does no harm.
    func hasHandEdits() -> Bool {
        do {
            return try MusePlanUpdater.hasHandEdits(in: context, memory: memory)
        } catch {
            log(error, while: "Looking for changes made by hand")
            return true
        }
    }

    func markLineSeen() {
        memory.lineIsSeen = true
        refresh()
    }

    /// "Plan changes" was opened. It doesn't show a plan that couldn't be used, so a line about that still comes.
    func planChangesOpened() {
        if problem == nil { markLineSeen() }
    }

    // MARK: - Opening and leaving the app

    func appBecameActive() {
        schedule.becameActive()
        pendingChange?.cancel()
        loadAddress()
        refresh()
        startSync(.opened)
    }

    /// Called as soon as the app is no longer active, which is before it is in the background. That leaves iOS
    /// time to grant the extra time. The phone is often locked right after a workout is finished, so a change still
    /// waiting for its delay is sent now, and a workout that is just being ended as soon as that is saved.
    /// No other sync starts until the app is active again.
    func appLeft() {
        pendingChange?.cancel()
        pendingRetry?.cancel()
        let leaving = schedule.left(
            // After a restore that broke off, what is in the store isn't the user's.
            sendsChanges: state == .on && memory.sendsChanges && appState.launch == .ready,
            workoutIsUnfinished: checkForUnfinishedWorkout(),
            workoutIsEnding: appState.pendingEnd != nil)
        // Asked for before the sync starts, as there may be no time afterwards.
        if leaving.needsBackgroundTime { beginBackgroundTask() }
        if leaving.startsSync { startSync(.changed) }
    }

    /// A sync can't be cancelled. If the time runs out, iOS cuts its request off and the next sync repairs it.
    private func beginBackgroundTask() {
        guard backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Muse sync") { [weak self] in
            _ = self?.schedule.workoutEndingIsOver()
            self?.endBackgroundTask()
        }
    }

    /// Call it once the app has carried out Finish or Discard, also when that failed.
    func workoutEndingIsOver() {
        if schedule.workoutEndingIsOver() { endBackgroundTask() }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    // MARK: - Syncing

    /// Runs after every save.
    private func storeChanged() {
        let wasUnfinished = isWorkoutUnfinished
        // Starting a workout, from any screen, puts the line on the Plan tab away.
        if checkForUnfinishedWorkout(), !wasUnfinished { markLineSeen() }
        syncSoon()
    }

    /// Updates and returns `isWorkoutUnfinished`. True, which holds everything back, if it can't be read.
    @discardableResult
    private func checkForUnfinishedWorkout() -> Bool {
        do {
            isWorkoutUnfinished = try !MusePlanUpdater.canApply(in: context)
        } catch {
            log(error, while: "Looking for an unfinished workout")
            isWorkoutUnfinished = true
        }
        return isWorkoutUnfinished
    }

    /// Syncs once nothing has changed for `changeDelay`.
    private func syncSoon() {
        switch schedule.saved(
            isOn: state == .on, sendsChanges: memory.sendsChanges, workoutIsUnfinished: isWorkoutUnfinished) {
        case .startDelay: startDelay()
        case .syncNow:
            // The app has been left. Another sync may just have ended and given the extra time back.
            beginBackgroundTask()
            startSync(.changed)
        case .nothing: break
        }
    }

    private func startDelay() {
        pendingChange?.cancel()
        pendingChange = Task {
            do {
                try await Task.sleep(for: Self.changeDelay)
            } catch {
                return // cancelled while waiting: replaced by a newer change, no longer needed, or already sent
            }
            // The wait may have ended just before the cancel, which then comes too late to stop it.
            guard !Task.isCancelled, schedule.delayEnded(
                sendsChanges: memory.sendsChanges, workoutIsUnfinished: checkForUnfinishedWorkout())
            else { return }
            startSync(.changed)
        }
    }

    private func startSync(_ reason: MuseSync.Reason) {
        guard state == .on else { return }
        // Counted before the task runs, so that leaving the app right now sees it.
        schedule.syncStarted()
        Task {
            await sync.sync(reason)
            syncEnded()
        }
    }

    /// Does what the outcome of a sync asks for.
    private func syncEnded() {
        let wasLast = schedule.syncEnded()
        refresh()
        applyIfPossible()
        retryLater()
        if wasLast { endBackgroundTask() }
    }

    /// Tries again in a minute if the last sync failed, for as long as the app is open.
    private func retryLater() {
        pendingRetry?.cancel()
        guard schedule.retries(shouldRetry: memory.shouldRetry) else { return }
        pendingRetry = Task {
            do {
                try await Task.sleep(for: Self.retryDelay)
            } catch {
                return // cancelled while waiting
            }
            guard !Task.isCancelled, schedule.retries(shouldRetry: memory.shouldRetry) else { return }
            startSync(.changed)
        }
    }

    // MARK: - Plans

    /// Applies the waiting plans, if that disturbs nothing right now. Otherwise they keep waiting:
    /// `RootView` calls this again when it may have become possible. After a failure they wait for the next
    /// opening of the app.
    func applyIfPossible() {
        // While connecting, the plans may be from an inbox that isn't accepted yet.
        guard state == .on, schedule.mayApply, !sync.isConnecting, appState.isQuiet else { return }
        let plans = sync.waitingPlans
        guard !plans.isEmpty, !checkForUnfinishedWorkout() else { return }

        let resultsBefore = memory.unreported
        var failed = false
        do {
            try MusePlanUpdater.apply(plans, in: context, memory: memory)
        } catch {
            log(error, while: "Applying a plan from Muse")
            failed = true
        }
        refresh()
        // What became of a plan isn't always a change that is saved, so a save alone wouldn't send it.
        if schedule.applied(failed: failed, hasNewResults: memory.unreported != resultsBefore) { syncSoon() }
    }

    /// Copies what the screens show. Call it after everything that may have changed `MuseMemory`.
    func refresh() {
        state = memory.connectionState(hasSavedAddress: sync.transport != nil).state
        update = memory.lastUpdate
        removalQuestion = memory.removalQuestion
        problem = memory.problem
        lineIsSeen = memory.lineIsSeen
        lastSentAt = memory.lastSentAt
        sendingProblem = memory.sendingProblem(at: .now)
        hasWaitingPlans = !sync.waitingPlans.isEmpty
    }

    private func log(_ error: InboxKeychain.KeychainError) {
        Logger.muse.error("The Keychain failed with status \(error.status, privacy: .public)")
    }

    /// Only the kind of error: its description could quote the plan.
    private func log(_ error: any Error, while action: String) {
        let error = error as NSError
        Logger.muse.error("\(action, privacy: .public) failed: \(error.domain, privacy: .public) \(error.code, privacy: .public)")
    }
}
