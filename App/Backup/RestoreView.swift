import SwiftUI
import UniformTypeIdentifiers
import WorkoutCore

/// Welcome, and the way to a restored app. It stands in place of the tabs, so that none of them holds a workout or plan
/// day that is about to be replaced. This part connects the pages to `RestoreModel` and to Apple's folder picker.
struct RestoreView: View {
    @Environment(BackupController.self) private var backupController: BackupController?
    @Environment(MuseConnector.self) private var museConnector: MuseConnector?

    @State private var model: RestoreModel
    @State private var isPicking = false
    @State private var olderAreShown = false

    init(model: RestoreModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.background)
                .navigationTitle(model.canCancel ? "Restore" : "")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if model.canCancel {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel", action: model.cancel)
                                .tint(Theme.bright)
                        }
                    }
                }
                .navigationDestination(isPresented: $olderAreShown) {
                    OlderBackupsList(
                        lines: RestoreText.lines(model.choices.list, now: .now), current: shownFileName,
                        choose: chooseOlder)
                }
        }
        .tint(Theme.accent)
        .fileImporter(
            isPresented: $isPicking, allowedContentTypes: [.folder], allowsMultipleSelection: false,
            onCompletion: picked, onCancellation: pickingCancelled)
        .task {
            // From the Backup screen the user has asked to restore already.
            if case .choosingFolder = model.step { pickFolder() }
        }
    }

    @ViewBuilder private var page: some View {
        switch model.step {
        case .welcome(let problem):
            WelcomeView(
                wasCutOff: model.wasCutOff, problem: problem, isStarting: false, restore: pickFolder,
                startNew: model.startNew)
        case .startingNew:
            WelcomeView(wasCutOff: model.wasCutOff, problem: nil, isStarting: true, restore: {}, startNew: {})
        case .choosingFolder:
            // Behind the picker. The button is only needed if that doesn't open.
            RestorePage {} buttons: { AccentButton(title: "Choose folder", action: pickFolder) }
        case .looking:
            LookingForBackupsView()
        case .noBackup(let skipped):
            NoBackupView(
                reasons: RestoreText.cannotBeUsed(skipped, atMost: 3, now: .now), chooseFolder: pickFolder)
        case .offline:
            RestorePage {
                Text("No internet. The backup has to be downloaded first.")
                    .foregroundStyle(Theme.bright)
            } buttons: {
                AccentButton(title: "Try again", action: model.tryAgain)
                if hasOlder { AccentTextButton(title: "Older backups", action: showOlder) }
            }
        case .folderFailed(let reason):
            RestorePage {
                Text(reason)
                    .foregroundStyle(Theme.bright)
            } buttons: {
                AccentButton(title: "Choose folder", action: pickFolder)
            }
        case .preview(let candidate, let refused):
            RestorePreviewList(
                summary: RestoreSummary(candidate, refused: refused, now: .now),
                isNewest: candidate.fileName == model.choices.newest?.fileName && !model.choices.hasNewer,
                hasNewer: model.choices.hasNewer, hasOlder: hasOlder, showNewest: model.showNewest,
                restore: model.restore, showOlder: showOlder)
        case .restoring:
            RestorePage {
                ProgressView()
                RestorePageTitle(title: "Restoring…")
            } buttons: {}
        case .failed:
            RestoreFailedView(
                tryAgain: model.restore, showOlder: showOlderAfterFailure, startNew: startNewAfterFailure)
        case .dataIsNew:
            RestorePage {
                Text("The app has new data now, so nothing was restored.")
                    .foregroundStyle(Theme.bright)
            } buttons: {
                AccentButton(title: "Done", action: model.cancel)
            }
        case .done(let counts):
            RestoreDoneView(
                counts: counts, isMuseConnected: museConnector.map { $0.state != .notSetUp } ?? false,
                needsFolder: backupController?.status.folderName == nil,
                isChoosing: backupController?.isChoosing ?? false, refusal: backupController?.refusal,
                chooseFolder: pickFolder, finish: model.finish)
        }
    }

    /// Only offered at Welcome: a backup that keeps failing must not be the end there.
    private var showOlderAfterFailure: (() -> Void)? {
        guard model.isWelcome, hasOlder else { return nil }
        return { showOlder() }
    }

    /// Only offered at Welcome.
    private var startNewAfterFailure: (() -> Void)? {
        guard model.isWelcome else { return nil }
        return { model.startNew() }
    }

    // MARK: - Older backups

    private var hasOlder: Bool { !model.choices.list.isEmpty }

    private var shownFileName: String? {
        if case .preview(let candidate, _) = model.step { candidate.fileName } else { nil }
    }

    private func showOlder() {
        olderAreShown = true
    }

    private func chooseOlder(_ fileName: String) {
        olderAreShown = false
        model.choose(fileName)
    }

    // MARK: - Picking a folder

    private func pickFolder() {
        // UI tests never open Apple's picker.
        if let url = backupController?.fakeFolderURL {
            use(url)
        } else {
            isPicking = true
        }
    }

    private func picked(_ result: Result<[URL], any Error>) {
        switch result {
        case .success(let urls):
            if let url = urls.first { use(url) }
        case .failure(let error):
            if case .done = model.step {
                backupController?.pickingFailed(error)
            } else {
                model.pickingFailed(error)
            }
        }
    }

    /// After a restore it is the folder for new backups; before, the one to look in.
    private func use(_ url: URL) {
        guard case .done = model.step else {
            model.lookIn(url)
            return
        }
        // Goes on if the screen is left meanwhile.
        Task { await backupController?.chooseFolder(url) }
    }

    private func pickingCancelled() {
        // Then there is nothing to see here.
        if case .choosingFolder = model.step { model.cancel() }
    }
}
