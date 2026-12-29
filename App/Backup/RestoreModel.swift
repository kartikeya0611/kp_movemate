import Foundation
import Observation
import OSLog
import SwiftData
import WorkoutCore

/// The way from Welcome, or from the Backup screen, to a restored app: looks for backups in the folder the user picks,
/// and restores the one they choose. What is restored and what a cut-off means is decided in `RestoreSession`.
///
/// While it is there, no tab is on screen. Until `restore` nothing in the app changes.
@Observable @MainActor
final class RestoreModel {
    enum Step {
        /// Restore, or start new? `problem`: why starting new didn't work.
        case welcome(problem: String?)
        case startingNew
        /// From the Backup screen, while Apple's picker is open.
        case choosingFolder
        case looking
        /// None can be used; why not, if there are any at all.
        case noBackup([SkippedBackup])
        case offline
        /// Why nothing could be looked up in the folder.
        case folderFailed(String)
        /// `refused`: an older one the user chose instead, which can't be used.
        case preview(RestoreCandidate, refused: [SkippedBackup])
        case restoring
        /// The restore didn't work, and nothing has changed.
        case failed
        /// Something was saved since the Backup screen offered to restore.
        case dataIsNew
        case done(BackupCounts)
    }

    /// How often the folder is looked at while the screen is open: the files may still be arriving from iCloud.
    private static let timeBetweenLooks = Duration.seconds(3)

    private(set) var step: Step
    /// What else is in the folder.
    private(set) var choices = RestoreChoices()

    private let appState: AppState
    private let backupController: BackupController
    private let context: ModelContext
    /// Carries out Start new and opens the app. Throws only if nothing has changed.
    private let startNewApp: () throws -> Void
    /// Opens the app.
    private let openApp: () -> Void

    /// The folder the user picked, and what became known about it.
    private var url: URL?
    private var folderChoice: BackupController.FolderChoice?
    private var folder: (any BackupFolder)?
    /// The backup last looked for, or nil for the newest.
    private var wanted: String?
    /// The backup in the preview.
    private var candidate: RestoreCandidate?
    private var looking: Task<Void, Never>?

    init(
        appState: AppState, backupController: BackupController, context: ModelContext,
        startNewApp: @escaping () throws -> Void, openApp: @escaping () -> Void
    ) {
        self.appState = appState
        self.backupController = backupController
        self.context = context
        self.startNewApp = startNewApp
        self.openApp = openApp
        step = appState.launch == .ready ? .choosingFolder : .welcome(problem: nil)
    }

    /// Whether the user must still choose between restoring and starting new. If not, an app in use is behind this.
    var isWelcome: Bool { appState.launch != .ready }
    /// Whether an earlier restore left the store in a state that isn't the user's data.
    var wasCutOff: Bool { appState.launch == .welcomeAfterCutOff }
    /// Whether this can be left without having decided anything.
    var canCancel: Bool {
        switch step {
        case .choosingFolder, .looking, .noBackup, .offline, .folderFailed, .preview: true
        case .failed: !isWelcome
        case .welcome, .startingNew, .restoring, .dataIsNew, .done: false
        }
    }

    // MARK: - Looking for backups

    /// The user picked a folder. What was known about an earlier one is forgotten.
    func lookIn(_ url: URL) {
        self.url = url
        folderChoice = nil
        folder = nil
        choices = RestoreChoices()
        look(for: nil)
    }

    func pickingFailed(_ error: any Error) {
        log(error, while: "Picking a folder")
        looking?.cancel()
        step = .folderFailed(BackupProblem.other("Picking failed").refusal)
    }

    func tryAgain() {
        look(for: wanted)
    }

    /// Shows the backup that has arrived meanwhile.
    func showNewest() {
        look(for: nil)
    }

    /// Shows an older backup, or goes back to the newest.
    func choose(_ fileName: String) {
        if case .preview = step, candidate?.fileName == fileName { return }
        look(for: fileName)
    }

    /// Nothing here waits for a cancelled look: opening a folder can hang.
    private func look(for fileName: String?) {
        looking?.cancel()
        wanted = fileName
        step = .looking
        looking = Task { await keepLooking(for: fileName) }
    }

    /// Looks until there is a backup to show, and then whether a newer one arrives. After every wait it may have been
    /// cancelled; then nothing it found counts.
    private func keepLooking(for fileName: String?) async {
        do throws(BackupProblem) {
            let folder = try await openFolder()
            while !Task.isCancelled {
                let files = try await folder.files()
                guard !Task.isCancelled else { return }
                choices.listed(files)
                let found = try await RestoreFinder.find(fileName, in: folder)
                guard !Task.isCancelled else { return }
                if show(found, for: fileName) { break }
                await Self.waitForNextLook()
            }
            while !Task.isCancelled {
                await Self.waitForNextLook()
                // A failure doesn't matter: the backup in the preview is on the phone already.
                guard let files = try? await folder.files(), !Task.isCancelled else { continue }
                choices.listed(files)
            }
        } catch {
            guard !Task.isCancelled else { return }
            step = error == .offline ? .offline : .folderFailed(error.refusal)
        }
    }

    private static func waitForNextLook() async {
        // Ends early only when the look is cancelled, and that is checked next.
        try? await Task.sleep(for: timeBetweenLooks)
    }

    private func openFolder() async throws(BackupProblem) -> any BackupFolder {
        if let folder { return folder }
        guard let url else { throw .other("No folder was picked") }
        let folderChoice = try await backupController.describeFolder(url)
        guard !Task.isCancelled else { throw .cancelled }
        // The bookmark was made a moment ago, so no newer one comes.
        let folder = backupController.openFolder(folderChoice.bookmark) { _ in }
        self.folderChoice = folderChoice
        self.folder = folder
        return folder
    }

    /// Returns whether there is a backup to show.
    private func show(
        _ found: (candidate: RestoreCandidate?, skipped: [SkippedBackup]), for fileName: String?
    ) -> Bool {
        if let candidate = found.candidate {
            if fileName == nil { choices.foundNewest(candidate) }
            // The newest, chosen from the list, still says what was skipped for it.
            let isNewest = candidate.fileName == choices.newest?.fileName
            show(isNewest ? choices.newest ?? candidate : candidate)
            return true
        }
        if fileName != nil, let newest = choices.newest {
            show(newest, refused: found.skipped)
            return true
        }
        step = .noBackup(found.skipped)
        return false
    }

    private func show(_ candidate: RestoreCandidate, refused: [SkippedBackup] = []) {
        self.candidate = candidate
        step = .preview(candidate, refused: refused)
    }

    // MARK: - Restoring

    /// Restores the backup in the preview.
    func restore() {
        switch step {
        case .preview, .failed: break
        default: return
        }
        guard let candidate, let folderChoice else { return }
        looking?.cancel()
        step = .restoring
        Task {
            await Self.letScreenDraw()
            await replaceData(with: candidate, from: folderChoice)
        }
    }

    /// Restoring and starting new block the main thread, so what the screen shows meanwhile must be there before. The
    /// screen is drawn at the end of the same turn of the main thread in which `step` has changed.
    private static func letScreenDraw() async {
        try? await Task.sleep(for: .milliseconds(100))
    }

    /// Suspends nowhere: nothing may be saved between the last look at the data and the restore, or between that and
    /// telling everyone.
    private func replaceData(with candidate: RestoreCandidate, from folder: BackupController.FolderChoice) async {
        let session = appState.restoreSession(in: context)
        do {
            // At Welcome nothing in the store is the user's.
            if !isWelcome, try !session.canStillRestore() {
                Logger.backup.notice("Not restored: the data has changed")
                step = .dataIsNew
                return
            }
            try await session.restore(
                candidate, bookmark: folder.isInICloudDrive ? folder.bookmark : nil,
                folderName: folder.isInICloudDrive ? folder.name : nil, now: .now)
        } catch {
            log(error, while: "Restoring")
            if appState.backupMemory.restoreIsUnfinished {
                // From here only another restore, or starting new, leads back to the tabs.
                appState.launch = .welcomeAfterCutOff
                appState.isRestoring = false
                step = .welcome(problem: nil)
            } else {
                step = .failed
            }
            return
        }
        backupController.restoreFinished()
        Logger.backup.notice("Restored: \(candidate.header.counts.workouts) workouts")
        step = .done(candidate.header.counts)
    }

    // MARK: - Leaving

    func startNew() {
        switch step {
        case .welcome: break
        case .failed where isWelcome: break
        default: return
        }
        step = .startingNew
        Task {
            await Self.letScreenDraw()
            do {
                try startNewApp()
            } catch {
                log(error, while: "Starting new")
                step = .welcome(problem: "Starting new didn't work. Nothing has changed.")
            }
        }
    }

    /// Back to where the user came from, at once.
    func cancel() {
        looking?.cancel()
        if isWelcome {
            step = .welcome(problem: nil)
        } else {
            appState.openBackup()
            openApp()
        }
    }

    /// After a restore.
    func finish() {
        openApp()
    }

    /// Only the kind of error.
    private func log(_ error: any Error, while action: String) {
        let error = error as NSError
        let code = "\(error.domain) \(error.code)"
        Logger.backup.error("\(action, privacy: .public) failed: \(code, privacy: .public)")
    }
}
