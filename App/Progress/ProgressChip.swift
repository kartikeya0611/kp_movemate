import SwiftUI

/// One of a few choices, lime when chosen.
struct ProgressChip: View {
    let title: String
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            Text(title)
                .font(isSelected ? .footnote.weight(.semibold) : .footnote)
                .foregroundStyle(isSelected ? .black : .primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(isSelected ? Theme.lime : Color(white: 0.17), in: .capsule)
                // The touch area; the chip itself is lower.
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
