#if DEBUG
import SwiftUI
import WorkoutCore

/// Made-up states of the Backup screen, for previews only.
@MainActor
enum PreviewBackup {
    static let notSetUp = status(folderName: nil, last: nil)
    static let normal = status(last: backup(daysAgo: 0, .uploaded))
    static let waiting = status(last: backup(daysAgo: 0, .waiting), isLowPower: true)
    static let stopped = status(last: backup(daysAgo: 9, .uploaded), problem: .folderMissing)

    static func screen(_ status: BackupStatus, refusal: String? = nil, canRestore: Bool = false) -> some View {
        BackupContent(
            status: status, isRunning: false, isChoosing: false, refusal: refusal, chooseFolder: {},
            backUpNow: { .upToDate }, restore: canRestore ? {} : nil)
    }

    private static func status(
        folderName: String? = "Workout Backups", last: LastBackup?, problem: BackupProblem? = nil,
        isLowPower: Bool = false
    ) -> BackupStatus {
        BackupStatus(
            folderName: folderName, last: last, problem: problem, isLowPower: isLowPower, isOnline: true, now: .now)
    }

    private static func backup(daysAgo: Double, _ upload: UploadState) -> LastBackup {
        LastBackup(
            fileName: "made-up.json", date: .now.addingTimeInterval(-daysAgo * 86_400), checksum: "made-up",
            counts: BackupCounts(workouts: 48, planDays: 5, bodyMetrics: 12), kind: .finished, upload: upload)
    }
}
#endif
