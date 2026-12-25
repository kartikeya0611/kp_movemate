import SwiftUI

/// One row of a Progress card: a name, and something on the right. With very large text the two are stacked.
struct ProgressLine<Name: View, Detail: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @ViewBuilder let name: Name
    @ViewBuilder let detail: Detail

    var body: some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 10))
        layout {
            name
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            detail
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .multilineTextAlignment(isStacked ? .leading : .trailing)
        }
        .padding(.vertical, 7)
        .frame(minHeight: 44)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
