#if DEBUG
import SwiftUI
import WorkoutCore

// The four states of the Backup screen, and a refused folder, with made-up data.

#Preview("Before setup") {
    NavigationStack { PreviewBackup.screen(PreviewBackup.notSetUp) }
}

#Preview("Normal") {
    NavigationStack { PreviewBackup.screen(PreviewBackup.normal) }
}

#Preview("Not in iCloud yet") {
    NavigationStack { PreviewBackup.screen(PreviewBackup.waiting) }
}

#Preview("Stopped") {
    NavigationStack { PreviewBackup.screen(PreviewBackup.stopped) }
}

#Preview("Refused folder") {
    NavigationStack {
        PreviewBackup.screen(PreviewBackup.normal, refusal: BackupProblem.notInICloudDrive.refusal)
    }
}
#endif
