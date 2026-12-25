import Foundation
import Observation
import OSLog
import SwiftData
import UIKit
import WorkoutCore

/// Connects the app to the inbox: decides when to sync and when a plan from Muse is applied, and tells the
/// screens about both. The rules are in WorkoutCore (`MuseSync`, `MusePlanUpdater`, `MuseMemory`).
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
    private var hasWaitingPlans = false

    /// Whether a workout is unfinished, as of the last save.
    private(set) var isWorkoutUnfinished = false
    /// True when a plan is here and an unfinished workout holds it back.
    var isWaitingForWorkout: Bool { state == .on && hasWaitingPlans && isWorkoutUnfinished }

    private let context: ModelContext
    private let appState: AppState
    private let memory: MuseMemory
    private let sync: MuseSync
    /// Nil with the fake inbox, which has no address to keep.
    private let keychain: InboxKeychain?
    private let makeTransport: (InboxAddress) -> any InboxTransport

    /// True until the Keychain could be read.
    private var addressIsUnread = true
    private var isActive = false
    /// The sync waiting for `changeDelay` to pass, if any.
    private var pendingChange: Task<Void, Never>?
    /// The next try after a failed sync, if any.
    private var pendingRetry: Task<Void, Never>?
    /// Syncs started here that haven't ended.
    private var syncsUnderWay = 0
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
    /// If the Keychain can't be read, nothing is deleted and becoming active tries again.
    private func loadAddress() {
        guard addressIsUnread, let keychain else { return }
        do {
            let address = try keychain.load()
            addressIsUnread = false
            if memory.connectionState(hasSavedAddress: address != nil).deleteSavedAddress {
                try keychain.delete()
            } else if let address {
                sync.transport = makeTransport(address)
            }
        } catch {
            Logger.muse.error("The Keychain failed with status \(error.status, privacy: .public)")
        }
    }

    // MARK: - The user's choices

    /// Tries the inbox with a complete sync, and uses it from then on only if that worked.
    /// Otherwise the earlier connection, if any, goes on. Returns what went wrong, or nil.
    func connect(_ address: InboxAddress) async -> SendingProblem? {
        let problem = await whileSyncing {
            await sync.connect(to: makeTransport(address)) { try keychain?.save(address) }
        }
        if problem == nil {
            addressIsUnread = false
            // For what was saved while connecting.
            syncSoon()
        } else if memory.sendsChanges {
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
            pendingChange?.cancel()
            pendingRetry?.cancel()
        }
    }

    /// Answers "Muse suggests removing …".
    func answerRemoval(remove: Bool) throws {
        defer { planWasHandled() }
        try MusePlanUpdater.answerRemoval(remove: remove, in: context, memory: memory)
    }

    /// Puts the plan back as it was before the last update.
    func undo() throws {
        defer { planWasHandled() }
        try MusePlanUpdater.undo(in: context, memory: memory)
    }

    func markLineSeen() {
        memory.lineIsSeen = true
        refresh()
    }

    // MARK: - Opening and leaving the app

    func appBecameActive() {
        isActive = true
        loadAddress()
        refresh()
        startSync(.opened)
    }

    /// Called as soon as the app is no longer active, which is before it is in the background. That leaves iOS
    /// time to grant the extra time. No sync starts until it is active again.
    func appLeft() {
        isActive = false
        pendingRetry?.cancel()
        guard syncsUnderWay > 0, backgroundTask == .invalid else { return }
        // A sync can't be cancelled. If the time runs out, iOS cuts its request off and the next sync repairs it.
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Muse sync") { [weak self] in
            self?.endBackgroundTask()
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    // MARK: - Syncing

    /// Runs after every save.
    private func storeChanged() {
        checkForUnfinishedWorkout()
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

    /// Syncs once nothing has changed for `changeDelay`. Not while a workout is unfinished: ticking a set would
    /// start one each time, and the save that ends the workout comes back here. Not when the app was left
    /// either: opening it syncs.
    private func syncSoon() {
        guard state == .on else { return }
        pendingChange?.cancel()
        pendingChange = Task {
            do {
                try await Task.sleep(for: Self.changeDelay)
            } catch {
                return // cancelled while waiting: something newer changed, or sharing was switched off
            }
            // The wait may have ended just before the cancel, which then comes too late to stop it.
            guard !Task.isCancelled, isActive, memory.sendsChanges, !checkForUnfinishedWorkout() else { return }
            await syncNow(.changed)
        }
    }

    private func startSync(_ reason: MuseSync.Reason) {
        guard state == .on, isActive else { return }
        Task { await syncNow(reason) }
    }

    private func syncNow(_ reason: MuseSync.Reason) async {
        await whileSyncing { _ = await sync.sync(reason) }
    }

    /// Does `work`, which talks to the inbox, and then what its outcome asks for.
    private func whileSyncing<Result>(_ work: () async -> Result) async -> Result {
        syncsUnderWay += 1
        let result = await work()
        syncsUnderWay -= 1
        refresh()
        applyIfPossible()
        retryLater()
        if syncsUnderWay == 0 { endBackgroundTask() }
        return result
    }

    /// Tries again in a minute if the last sync failed, for as long as the app is open.
    private func retryLater() {
        pendingRetry?.cancel()
        guard isActive, memory.shouldRetry else { return }
        pendingRetry = Task {
            do {
                try await Task.sleep(for: Self.retryDelay)
            } catch {
                return // cancelled while waiting
            }
            guard !Task.isCancelled, isActive, memory.shouldRetry else { return }
            await syncNow(.changed)
        }
    }

    // MARK: - Plans

    /// Applies the waiting plans, if that disturbs nothing right now. Otherwise they keep waiting:
    /// `RootView` calls this again when it may have become possible.
    func applyIfPossible() {
        // While connecting, the plans may be from an inbox that isn't accepted yet.
        guard state == .on, isActive, !sync.isConnecting, appState.isQuiet else { return }
        let plans = sync.waitingPlans
        guard !plans.isEmpty, !checkForUnfinishedWorkout() else { return }
        do {
            try MusePlanUpdater.apply(plans, in: context, memory: memory)
        } catch {
            // What wasn't applied is still waiting.
            log(error, while: "Applying a plan from Muse")
        }
        planWasHandled()
    }

    /// Shows the outcome, and sends it: what became of a plan isn't always a change that is saved.
    private func planWasHandled() {
        refresh()
        syncSoon()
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

    /// Only the kind of error: its description could quote the plan.
    private func log(_ error: any Error, while action: String) {
        let error = error as NSError
        Logger.muse.error("\(action, privacy: .public) failed: \(error.domain, privacy: .public) \(error.code, privacy: .public)")
    }
}
