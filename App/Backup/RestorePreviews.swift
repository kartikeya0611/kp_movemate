#if DEBUG
import SwiftUI
import WorkoutCore

// The pages of the way to a restored app, with made-up data. Those of Welcome are in its own file.

#Preview("Looking") {
    LookingForBackupsView()
}

#Preview("No backup") {
    NoBackupView(reasons: []) {}
}

#Preview("All damaged") {
    NoBackupView(reasons: [
        "The backup from yesterday can't be used. This backup is damaged.",
        "The backup from 20 Dec can't be used. This backup is damaged.",
        "The backup from 19 Dec can't be used. This backup is damaged.",
        "And 27 more.",
    ]) {}
}

#Preview("Backup found") {
    RestorePreviewList(
        summary: RestoreSummary(
            date: "Today, 7:40 pm", workouts: "48", lastWorkout: "Pull, today", planDays: "5", bodyWeights: "12",
            notes: []),
        isNewest: true, hasNewer: false, hasOlder: true, showNewest: {}, restore: {}, showOlder: {})
}

#Preview("Everything to say") {
    RestorePreviewList(
        summary: RestoreSummary(
            date: "24 Dec, 7:40 pm", workouts: "3", lastWorkout: "Delts + Arms, 24 Dec", planDays: "5",
            bodyWeights: "12", notes: [
                "The backup from 26 Dec can't be used. This backup is damaged.",
                "The backup from 20 Dec has more workouts.",
            ]),
        isNewest: false, hasNewer: true, hasOlder: true, showNewest: {}, restore: {}, showOlder: {})
}

#Preview("Older backups") {
    NavigationStack {
        OlderBackupsList(
            lines: [
                RestoreText.Line(fileName: "a", date: "Today", workouts: "48 workouts"),
                RestoreText.Line(fileName: "b", date: "24 Dec, 7:42 pm", workouts: "47 workouts"),
                RestoreText.Line(fileName: "c", date: "24 Dec, 8:30 am", workouts: "1 workout"),
            ],
            current: "a") { _ in }
    }
}

#Preview("Failed") {
    RestoreFailedView(tryAgain: {}, showOlder: {}, startNew: {})
}

#Preview("Done") {
    RestoreDoneView(
        counts: BackupCounts(workouts: 48, planDays: 5, bodyMetrics: 12), isMuseConnected: false, needsFolder: false,
        isChoosing: false, refusal: nil, chooseFolder: {}, finish: {})
}

#Preview("Done, no backup folder") {
    RestoreDoneView(
        counts: BackupCounts(workouts: 1, planDays: 1, bodyMetrics: 1), isMuseConnected: false, needsFolder: true,
        isChoosing: false, refusal: BackupProblem.notInICloudDrive.refusal, chooseFolder: {}, finish: {})
}
#endif
