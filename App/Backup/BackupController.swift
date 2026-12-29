import Foundation
import Network
import Observation
import OSLog
import SwiftData
import UIKit
import WorkoutCore

/// Connects the app to its backups: notices changes, starts backups when `BackupSchedule` says so, and tells the
/// screens how they stand. The work is done by `BackupRunner`; what must survive a launch is in `BackupMemory`.
///
/// Made in `WorkoutApp.init` and lives as long as the app. No failure here ever shows an alert, and nothing in the
/// app waits for a backup. Until a folder is chosen it only notes that something changed.
@Observable @MainActor
final class BackupController {
    /// What `PickedBackupFolder.describe` tells about a folder.
    typealias FolderChoice = (bookmark: Data, name: String, isInICloudDrive: Bool)

    /// After a backup: 5, 30 and 120 seconds later, as each wait begins when the one before has ended.
    private static let looksAfterBackup: [Duration] = [.seconds(5), .seconds(25), .seconds(90)]
    /// Finding the folder was never seen to hang, but nothing promises that it can't. A backup is then tried anyway,
    /// so that the trouble gets noted.
    private static let longestLook = Duration.seconds(10)

    // Copies of what `BackupMemory` holds, because screens can't observe that. See `show`.
    private(set) var status: BackupStatus
    /// The line on the Plan tab, if there is something to say.
    private(set) var notice: BackupNotice?
    private(set) var isRunning = false
    /// Whether the store holds nothing of the user's yet, as `checkCanRestore` found. Any save puts it back to false.
    private(set) var canRestore = false
    /// Whether the folder chosen last is still being looked at.
    private(set) var isChoosing = false
    /// Why the folder just chosen wasn't taken. The one before stays in use, so `status` doesn't change. It goes with the
    /// next choice, or with `forgetRefusal`.
    private(set) var refusal: String?

    /// In UI tests, the folder that "Choose folder" takes at once, without Apple's picker. Nil otherwise.
    let fakeFolderURL: URL?
    /// Tells what a folder from the picker is. It can take long, or never answer.
    let describeFolder: @Sendable (URL) async throws(BackupProblem) -> FolderChoice
    /// Opens the folder of a bookmark. The closure gets the bookmark to keep instead; see `PickedBackupFolder`.
    let openFolder: (Data, @escaping @Sendable (Data) -> Void) -> any BackupFolder

    private let context: ModelContext
    private let appState: AppState
    private let watchLink: WatchLink?
    private let museConnector: MuseConnector?
    private let memory: BackupMemory
    private let runner: BackupRunner
    private let network = NWPathMonitor()
    private var isOnline = true

    private var schedule = BackupSchedule()
    /// False until the first-launch work is done. Until then changes are only noted: a backup must not catch the
    /// store between being emptied and holding the starter data. It stays false when the Watch starts the app in
    /// the background.
    private var isSetUp = false
    private var isActive = false
    private var openings = 0
    /// Whether the folder was looked at since the app was opened. Until then `notice` could be out of date, so there is
    /// none.
    private var hasLooked = false
    /// Goes up with every folder chosen, so that only the last choice counts.
    private var choices = 0
    /// The looks after the last backup.
    private var looks: Task<Void, Never>?
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid

    private init(
        container: ModelContainer, appState: AppState, watchLink: WatchLink?, museConnector: MuseConnector?,
        fakeFolderURL: URL?,
        describeFolder: @escaping @Sendable (URL) async throws(BackupProblem) -> FolderChoice,
        openFolder: @escaping (Data, @escaping @Sendable (Data) -> Void) -> any BackupFolder
    ) {
        context = container.mainContext
        self.appState = appState
        self.watchLink = watchLink
        self.museConnector = museConnector
        self.fakeFolderURL = fakeFolderURL
        self.describeFolder = describeFolder
        self.openFolder = openFolder
        memory = appState.backupMemory
        // Before anything asks whether a backup is owed: this marks one that was cut off.
        runner = BackupRunner(
            container: container, memory: memory,
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")
        status = Self.status(memory, problem: memory.problem, isOnline: true)
        openChosenFolder()
        start()
    }

    /// The real controller. Call it once `AppState.launch` is settled.
    convenience init(
        container: ModelContainer, appState: AppState, watchLink: WatchLink?, museConnector: MuseConnector?
    ) {
        self.init(
            container: container, appState: appState, watchLink: watchLink, museConnector: museConnector,
            fakeFolderURL: nil, describeFolder: Self.describePicked,
            openFolder: { PickedBackupFolder(bookmark: $0, onNewBookmark: $1) })
    }

    #if DEBUG
    /// For UI tests: whatever is chosen, it is `fakeFolder`.
    convenience init(
        container: ModelContainer, appState: AppState, museConnector: MuseConnector?, fakeFolder: FakeBackupFolder
    ) {
        self.init(
            container: container, appState: appState, watchLink: nil, museConnector: museConnector,
            fakeFolderURL: URL(filePath: "/made-up"),
            describeFolder: { _ async throws(BackupProblem) in try await fakeFolder.choose() },
            openFolder: { _, _ in fakeFolder })
    }
    #endif

    private func start() {
        // No queue, so this runs inside `save`. The main context saves on the main actor. The observer is never
        // removed: the controller lives as long as the app.
        NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: context, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?.storeChanged() }
        }
        network.pathUpdateHandler = { [weak self] path in
            let isOnline = path.status != .unsatisfied
            // Runs on the main queue, as started below.
            MainActor.assumeIsolated { self?.networkChanged(isOnline: isOnline) }
        }
        network.start(queue: .main)
    }

    // MARK: - The user's choices

    /// Uses the folder at `url`, from the picker, from now on, and starts a backup there. If it can't be used, the one
    /// before stays and `refusal` says why. Returns before the backup has ended.
    func chooseFolder(_ url: URL) async {
        choices += 1
        let choice = choices
        refusal = nil
        isChoosing = true
        // An earlier look may never end, so only the last one counts.
        defer {
            if choice == choices { isChoosing = false }
        }
        let folder: FolderChoice
        do throws(BackupProblem) {
            folder = try await describeFolder(url)
            guard folder.isInICloudDrive else { throw .notInICloudDrive }
        } catch {
            guard choice == choices else { return }
            Logger.backup.notice("Folder not taken: \(String(describing: error), privacy: .public)")
            refusal = error.refusal
            return
        }
        guard choice == choices else { return }
        Logger.backup.notice("Folder chosen")
        // No `await` in here: a backup must never see the new folder with what was known about the old one.
        memory.folderChosen(bookmark: folder.bookmark, name: folder.name)
        memory.requestBackup()
        openChosenFolder()
        show()
        // One under way is cut short by this, and the new one then comes after it.
        if let kind = schedule.manual() { start(kind) }
    }

    /// The picker couldn't hand over a folder. (Not when the user cancels it.)
    func pickingFailed(_ error: any Error) {
        log(error, while: "Picking a folder")
        refusal = BackupProblem.other("Picking failed").refusal
    }

    /// Call it when the screen that shows `refusal` opens: one from the last time, or that came after it was closed, is
    /// old news.
    func forgetRefusal() {
        refusal = nil
    }

    /// Returns when the backup has ended, with its outcome. Nil at once without a folder, or while another is under
    /// way: then this one comes after it.
    @discardableResult
    func backUpNow() async -> BackupRunner.Outcome? {
        guard runner.folder != nil else { return nil }
        memory.requestBackup()
        guard let kind = schedule.manual() else { return nil }
        return await start(kind).value
    }

    /// Looks at the folder again: for the Backup screen while it is open.
    func refresh() async {
        let before = memory.last?.upload
        await runner.refresh(now: .now)
        if let upload = memory.last?.upload, upload != before {
            Logger.backup.notice("The last backup is now \(String(describing: upload), privacy: .public)")
        }
        show()
    }

    /// Works out `canRestore`: call it when the Backup screen opens. It can read the whole store, so not more often.
    func checkCanRestore() {
        do {
            canRestore = try appState.restoreSession(in: context).canStillRestore()
        } catch {
            log(error, while: "Looking whether restoring is possible")
            canRestore = false
        }
    }

    // MARK: - Opening and leaving the app

    /// Call it only once the first-launch work is done.
    func appBecameActive() {
        // Once per launch is enough: no other version of the app can have run since.
        if !isSetUp { memory.lookedAtStore(finishedCount: finishedCount()) }
        isSetUp = true
        isActive = true
        openings += 1
        notice = nil
        // Now and not when the look has ended, because the app may be left before that.
        schedule.opened()
        guard runner.folder != nil else {
            hasLooked = true
            show()
            return
        }
        let opening = openings
        Task {
            await refresh()
            lookEnded(opening)
        }
        Task {
            // Never cancelled, so this can't end early.
            try? await Task.sleep(for: Self.longestLook)
            lookEnded(opening)
        }
    }

    /// The folder was looked at, or that takes too long. Only the first of both counts.
    private func lookEnded(_ opening: Int) {
        // Left meanwhile: then `appLeft` has seen to what changed, and the next opening looks again.
        guard opening == openings, isActive, !hasLooked else { return }
        hasLooked = true
        show()
        guard mayBackUp else { return }
        if let kind = schedule.lookedAtFolder(needsBackup: memory.needsBackup, isHeldBack: isHeldBack()) { start(kind) }
        Task { await runner.removeOldFiles() }
    }

    /// Called as soon as the app is no longer active, for the reasons given at `MuseConnector.appLeft`.
    func appLeft() {
        isActive = false
        hasLooked = false
        looks?.cancel()
        guard mayBackUp else { return }
        let leaving = schedule.left(
            hasChanges: memory.hasChanges, isHeldBack: isHeldBack(), workoutIsEnding: appState.pendingEnd != nil)
        // Asked for before the backup starts, as there may be no time afterwards.
        if leaving.needsBackgroundTime { beginBackgroundTask() }
        if let kind = leaving.start { start(kind) }
    }

    /// Call it once the app has carried out Finish or Discard, also when that failed.
    func workoutEndingIsOver() {
        if schedule.workoutEndingIsOver() { endBackgroundTask() }
    }

    /// A backup isn't cancelled when the time runs out. It goes on when the app does, and if the app is closed before
    /// that, `BackupMemory` still knows that it had started, and the next opening makes it again.
    private func beginBackgroundTask() {
        guard backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Backup") { [weak self] in
            Logger.backup.notice("The background time is over")
            _ = self?.schedule.workoutEndingIsOver()
            self?.endBackgroundTask()
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    // MARK: - Backups

    /// Whether backups may start by themselves. Never while the store may hold something that isn't the user's.
    private var mayBackUp: Bool { isSetUp && appState.holdsUserData && runner.folder != nil }

    /// Runs inside every save, so it must be quick.
    private func storeChanged() {
        if canRestore { canRestore = false }
        let finishedRose = memory.dataWasSaved(finishedCount: finishedCount())
        guard mayBackUp else { return }
        if let kind = schedule.saved(finishedRose: finishedRose, isHeldBack: isHeldBack()) { start(kind) }
    }

    /// Fetched, not counted: after a restore that failed, the first count can be wrong. Nil if it can't be read.
    private func finishedCount() -> Int? {
        do {
            return try context.fetchIdentifiers(
                FetchDescriptor<Workout>(predicate: #Predicate { $0.finishedAt != nil })).count
        } catch {
            log(error, while: "Counting the workouts")
            return nil
        }
    }

    /// Whether an unfinished workout holds backups back. True if that can't be read: the change stays noted.
    private func isHeldBack() -> Bool {
        do {
            let unfinished = try WorkoutSession.unfinished(in: context)
            return BackupSchedule.isHeldBack(unfinishedSince: unfinished?.startedAt, now: .now)
        } catch {
            log(error, while: "Looking for an unfinished workout")
            return true
        }
    }

    /// Starts the backup that `schedule` answered with. It is never cancelled.
    @discardableResult
    private func start(_ kind: BackupKind) -> Task<BackupRunner.Outcome, Never> {
        // Also while the app is open: the phone may be locked in the next moment.
        beginBackgroundTask()
        isRunning = true
        Logger.backup.notice("Backup started: \(kind.rawValue, privacy: .public)")
        return Task {
            let outcome = await runner.run(kind, now: .now)
            ended(outcome)
            return outcome
        }
    }

    private func ended(_ outcome: BackupRunner.Outcome) {
        if outcome != .failed, let last = memory.last {
            let outcome = String(describing: outcome)
            Logger.backup.notice("Backup finished: \(last.counts.workouts) workouts, \(outcome, privacy: .public)")
        }
        let (next, isIdle) = schedule.ended(
            succeeded: outcome != .failed, hasChanges: memory.hasChanges, isHeldBack: isHeldBack(),
            mayBackUp: mayBackUp)
        isRunning = false
        show()
        lookAgainLater()
        if let next {
            start(next)
        } else if isIdle {
            endBackgroundTask()
        }
    }

    /// Looks a few times whether the last backup has reached iCloud, for as long as the app is open.
    private func lookAgainLater() {
        looks?.cancel()
        guard isActive else { return }
        looks = Task {
            for wait in Self.looksAfterBackup {
                do {
                    try await Task.sleep(for: wait)
                } catch {
                    return // the app was left, or another backup has ended
                }
                guard !Task.isCancelled, let last = memory.last, last.upload != .uploaded else { return }
                await refresh()
            }
        }
    }

    // MARK: - The folder

    /// Hands the runner the folder that `memory` knows. One that can't be found any more is handed over too: its calls
    /// then fail, and so the problem gets known.
    private func openChosenFolder() {
        guard let bookmark = memory.bookmark else {
            runner.folder = nil
            return
        }
        runner.folder = openFolder(bookmark) { [memory] newBookmark in
            Task { @MainActor in
                // Not if another folder was chosen meanwhile, nor a second time. The runner keeps its folder, as a new
                // one would cut a backup short.
                if memory.bookmark == bookmark { memory.bookmark = newBookmark }
            }
        }
    }

    /// On a thread of its own, because it waits for iCloud.
    private nonisolated static func describePicked(_ url: URL) async throws(BackupProblem) -> FolderChoice {
        let result: Result<FolderChoice, BackupProblem> = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: Result { () throws(BackupProblem) in
                    try PickedBackupFolder.describe(url)
                })
            }
        }
        return try result.get()
    }

    // MARK: - After a restore

    /// Everything in the store was replaced. Tells all who hold copies of what was there before, in the order they
    /// need. Call it right after `RestoreSession.restore`, and after `startNew`, `LaunchSetup` and `setupFinished`
    /// when a restore had been cut off, with no `await` in between.
    ///
    /// It doesn't change `AppState.launch` or `isRestoring`: the screen that shows the outcome may still be up.
    func restoreFinished() {
        // First, or ending the rest would have the Watch told about a workout that is gone.
        watchLink?.forgetWorkouts()
        appState.rest.skip()
        appState.cardio.stop()
        appState.closeEverything()
        museConnector?.refresh()
        schedule.dataWasReplaced()
        choices += 1
        isChoosing = false
        refusal = nil
        canRestore = false
        openChosenFolder()
        show()
        watchLink?.sendCurrentSnapshot()
        // The Lock Screen card follows the saves and the countdowns by itself.
        Task { await refresh() }
    }

    // MARK: - What the screens show

    /// Copies what the screens show. Call it after everything that may have changed `BackupMemory`.
    private func show() {
        status = Self.status(memory, problem: memory.problem, isOnline: isOnline)
        guard hasLooked else { return }
        notice = BackupNotice(
            failingSince: memory.failingSince, waitingSince: memory.waitingSince, noFolderSince: memory.noFolderSince,
            now: .now)
    }

    private static func status(_ memory: BackupMemory, problem: BackupProblem?, isOnline: Bool) -> BackupStatus {
        BackupStatus(
            folderName: memory.folderName, last: memory.last, problem: problem,
            isLowPower: ProcessInfo.processInfo.isLowPowerModeEnabled, isOnline: isOnline, now: .now)
    }

    private func networkChanged(isOnline: Bool) {
        guard isOnline != self.isOnline else { return }
        self.isOnline = isOnline
        show()
    }

    /// Only the kind of error: its description could quote the user's data.
    private func log(_ error: any Error, while action: String) {
        let error = error as NSError
        let code = "\(error.domain) \(error.code)"
        Logger.backup.error("\(action, privacy: .public) failed: \(code, privacy: .public)")
    }
}
