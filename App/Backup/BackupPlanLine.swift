import SwiftUI
import WorkoutCore

/// The one line about backups on the Plan tab, below Muse's. Only when they have gone wrong for days.
struct BackupPlanLine: View {
    let notice: BackupNotice
    let open: () -> Void

    var body: some View {
        PlanLine(text: notice.text, action: notice.action, open: open)
    }
}

#Preview("Both lines") {
    ScrollView {
        VStack(alignment: .leading, spacing: 20) {
            PlanGreetingView()
            MusePlanLine(notice: .updated(days: ["Pull"])) {}
            BackupPlanLine(notice: .stopped) {}
            BackupPlanLine(notice: .notReachingICloud) {}
        }
        .padding()
    }
    .background(Theme.background)
}
