import SwiftUI

/// One of a few choices, orange when chosen.
struct ProgressChip: View {
    let title: String
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            Text(title)
                .font(isSelected ? .footnote.weight(.semibold) : .footnote)
                .foregroundStyle(isSelected ? Theme.onAccent : .primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(isSelected ? Theme.accent : Theme.control, in: .capsule)
                // The touch area; the chip itself is lower.
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
