import SwiftUI
import WorkoutCore

/// The card at the bottom of the set and rest screens: what to do next.
struct NextSetCard: View {
    let next: QueuedSet
    /// The exercise being done now. If `next` belongs to another one, the card names it.
    let currentSlotID: UUID?

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Next set")
                .foregroundStyle(.secondary)
            Text(next.valuesText)
                .font(.caption)
                .fontWeight(.semibold)
            Text(next.detail(after: currentSlotID))
                .foregroundStyle(.secondary)
        }
        .font(.footnote)
        .lineLimit(textSize.isAccessibilitySize ? nil : 1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(WatchTheme.card, in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}
