import SwiftUI

/// A titled box of short tips, such as "Do this" with a checkmark before each one.
struct TipsBox: View {
    let title: LocalizedStringKey
    let tips: [String]
    let systemImage: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
                .foregroundStyle(color)
                .accessibilityAddTraits(.isHeader)
            // By position: an exercise's form cues may repeat.
            ForEach(tips.enumerated(), id: \.offset) { _, tip in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    // Decoration: the title already says whether to do or avoid it.
                    Image(systemName: systemImage)
                        .font(.subheadline.bold())
                        .foregroundStyle(color)
                        .accessibilityHidden(true)
                    Text(tip)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Theme.surface, in: .rect(cornerRadius: 14))
    }
}
