import SwiftUI

/// A titled box of short tips, such as "Do this" with a ticked circle of `color` before each one.
struct TipsBox: View {
    /// The circle behind each mark, growing with the text.
    @ScaledMetric(relativeTo: .body) private var circleSize: CGFloat = 22

    let title: LocalizedStringKey
    let tips: [String]
    let systemImage: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            // By position: an exercise's form cues may repeat.
            ForEach(tips.enumerated(), id: \.offset) { _, tip in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    // Decoration: the title already says whether to do or avoid it.
                    Image(systemName: systemImage)
                        .font(.caption.bold())
                        .foregroundStyle(Theme.onAccent)
                        .frame(width: circleSize, height: circleSize)
                        .background(color, in: .circle)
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
