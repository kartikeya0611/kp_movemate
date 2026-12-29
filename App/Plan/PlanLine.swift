import SwiftUI

/// One line under the greeting on the Plan tab, in a card of its own: what is going on, and what tapping it does.
/// Without an action there is nothing to tap.
struct PlanLine: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let text: String
    let action: String?
    let open: () -> Void

    var body: some View {
        if let action {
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
            Text(text)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let action {
                Text(action)
                    .bold()
                    .foregroundStyle(Theme.accent)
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
