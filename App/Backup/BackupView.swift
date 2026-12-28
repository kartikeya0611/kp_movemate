import SwiftUI
import UniformTypeIdentifiers
import WorkoutCore

/// The Backup screen, opened from History: sets backups up, and says how they stand. This part connects it to the
/// controller and to Apple's folder picker; `BackupContent` is what is seen.
struct BackupView: View {
    @Environment(BackupController.self) private var backupController: BackupController?

    /// How often the folder is looked at while the screen is open.
    private static let timeBetweenLooks = Duration.seconds(10)

    @State private var isPicking = false
    /// How many chosen folders are being looked at. That can take long, and another can be chosen meanwhile.
    @State private var choosing = 0

    var body: some View {
        if let backupController {
            BackupContent(
                status: backupController.status, isRunning: backupController.isRunning, isChoosing: choosing > 0,
                refusal: backupController.refusal, chooseFolder: pickFolder, backUpNow: backupController.backUpNow)
                .fileImporter(isPresented: $isPicking, allowedContentTypes: [.folder], onCompletion: picked)
                .task { await keepLooking(backupController) }
                .onDisappear(perform: backupController.forgetRefusal)
        }
    }

    private func pickFolder() {
        // UI tests never open Apple's picker.
        if let url = backupController?.fakeFolderURL {
            choose(url)
        } else {
            isPicking = true
        }
    }

    private func picked(_ result: Result<URL, any Error>) {
        switch result {
        case .success(let url): choose(url)
        case .failure(let error): backupController?.pickingFailed(error)
        }
    }

    private func choose(_ url: URL) {
        guard let backupController else { return }
        choosing += 1
        // Goes on if the screen is closed meanwhile.
        Task {
            await backupController.chooseFolder(url)
            choosing -= 1
        }
    }

    /// A backup can reach iCloud at any moment, so the folder is looked at for as long as the screen is open.
    private func keepLooking(_ backupController: BackupController) async {
        backupController.checkCanRestore()
        while !Task.isCancelled {
            await backupController.refresh()
            // Ends early only when the screen closes, and then the loop ends too.
            try? await Task.sleep(for: Self.timeBetweenLooks)
        }
    }
}
