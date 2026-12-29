import SwiftUI
import WorkoutCore

/// After a restore: what is back, and what is left to do.
struct RestoreDoneView: View {
    let counts: BackupCounts
    let isMuseConnected: Bool
    /// Whether the backup came from outside iCloud Drive, so that new ones have nowhere to go yet.
    let needsFolder: Bool
    let isChoosing: Bool
    /// Why the folder just chosen for new backups wasn't taken.
    let refusal: String?
    let chooseFolder: () -> Void
    let finish: () -> Void

    var body: some View {
        RestorePage {
            RestorePageTitle(title: "Everything is back")
            Text(RestoreText.restored(counts))
            if !isMuseConnected {
                Text("To use Muse, connect it again.")
            }
            if let refusal {
                Text(refusal)
                    .foregroundStyle(Theme.softRed)
            }
        } buttons: {
            if needsFolder {
                AccentButton(title: "Choose backup folder", isWorking: isChoosing, action: chooseFolder)
                AccentTextButton(title: "Done", action: finish)
            } else {
                AccentButton(title: "Done", action: finish)
            }
        }
    }
}
