import SwiftUI

/// A titled text field, with what is wrong with it underneath. At the largest text sizes the title is above it.
struct MuseAddressRow<Field: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let title: LocalizedStringKey
    let problem: String?
    @ViewBuilder let field: Field

    var body: some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 10))
        VStack(alignment: .leading, spacing: 4) {
            layout {
                Text(title)
                    .accessibilityHidden(true)
                field
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .multilineTextAlignment(isStacked ? .leading : .trailing)
                    .frame(minHeight: 44)
                    // Its prompt would hide its name from VoiceOver.
                    .accessibilityLabel(Text(title))
            }
            if let problem {
                Text(problem)
                    .font(.footnote)
                    .foregroundStyle(Theme.softRed)
            }
        }
    }
}
