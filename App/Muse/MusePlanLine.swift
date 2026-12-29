import SwiftUI
import WorkoutCore

/// The one line about Muse under the greeting: what happened, and what tapping it opens.
struct MusePlanLine: View {
    let notice: MuseNotice
    let open: () -> Void

    var body: some View {
        PlanLine(text: notice.text, action: notice.action, open: open)
    }
}

#Preview("Every line") {
    ScrollView {
        VStack(alignment: .leading, spacing: 20) {
            PlanGreetingView()
            MusePlanLine(notice: .updated(days: ["Pull"])) {}
            MusePlanLine(notice: .updated(days: ["Pull", "Push", "Legs"])) {}
            MusePlanLine(notice: .updated(days: [])) {}
            MusePlanLine(notice: .removal(days: ["Upper"])) {}
            MusePlanLine(notice: .heldBack) {}
            MusePlanLine(notice: .unusable) {}
        }
        .padding()
    }
    .background(Theme.background)
}
