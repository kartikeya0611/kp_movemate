import SwiftUI
import WorkoutCore

/// The one line about Muse under the greeting: what happened, and what tapping it opens.
struct MusePlanLine: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let notice: MuseNotice
    let open: () -> Void

    var body: some View {
        if let action = notice.action {
            // All of it is the button, so it is easy to hit and VoiceOver reads it as one.
            Button(action: open) {
                card(action: action)
            }
            .buttonStyle(.plain)
        } else {
            card(action: nil)
        }
    }

    private func card(action: String?) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Text(notice.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let action {
                Text(action)
                    .bold()
                    .foregroundStyle(Theme.lime)
                    .layoutPriority(1)
            }
        }
        .font(.subheadline)
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(minHeight: 44)
        .background(Theme.surface, in: .rect(cornerRadius: 14))
        .contentShape(.rect)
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
