import SwiftUI
import WorkoutCore

/// What the Backup screen shows, from plain values, so that previews don't need a controller.
struct BackupContent: View {
    let status: BackupStatus
    let isRunning: Bool
    /// Whether a folder was picked and is still being looked at.
    let isChoosing: Bool
    /// Why the folder just chosen wasn't taken.
    let refusal: String?
    let chooseFolder: () -> Void
    let backUpNow: () async -> BackupRunner.Outcome?
    /// Nil when the app holds something of the user's, which a restore would replace.
    let restore: (() -> Void)?

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background)
            .navigationTitle("Backup")
            .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private var content: some View {
        if let folderName = status.folderName {
            BackupStatusList(
                status: status, folderName: folderName, isRunning: isRunning, isChoosing: isChoosing, refusal: refusal,
                chooseFolder: chooseFolder, backUpNow: backUpNow, restore: restore)
        } else {
            BackupSetupView(isChoosing: isChoosing, refusal: refusal, chooseFolder: chooseFolder, restore: restore)
        }
    }
}
