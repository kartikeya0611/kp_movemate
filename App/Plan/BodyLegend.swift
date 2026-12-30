import SwiftUI

/// What the colours of the large body mean, and which day is next.
struct BodyLegend: View {
    /// The next day's name; nil when every day is done.
    let next: String?

    @ScaledMetric(relativeTo: .subheadline) private var markSize = 12

    var body: some View {
        // Under each other when large text or a long name leaves no room for one line.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 22) { entries }
            VStack(alignment: .leading, spacing: 8) { entries }
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(Theme.secondaryText)
    }

    @ViewBuilder private var entries: some View {
        HStack(spacing: 8) {
            HStack(spacing: markSize / 4) {
                ForEach(SetShade.all, id: \.self) { shade in
                    RoundedRectangle(cornerRadius: markSize / 4)
                        .fill(shade)
                        .frame(width: markSize, height: markSize)
                }
            }
            .accessibilityHidden(true)
            Text("Fewer to more sets")
        }
        if let next {
            entry("Next: \(next)") {
                RoundedRectangle(cornerRadius: markSize / 4)
                    .strokeBorder(Theme.bright, lineWidth: 1.5)
            }
        } else {
            entry("Week done") {
                Image(systemName: "checkmark")
                    .resizable()
                    .scaledToFit()
                    .fontWeight(.heavy)
                    .foregroundStyle(Theme.accent)
            }
        }
    }

    private func entry(_ text: LocalizedStringKey, @ViewBuilder mark: () -> some View) -> some View {
        HStack(spacing: 8) {
            mark()
                .frame(width: markSize, height: markSize)
                .accessibilityHidden(true)
            Text(text)
        }
    }
}

#Preview {
    VStack(spacing: 24) {
        BodyLegend(next: "Legs")
        BodyLegend(next: nil)
        BodyLegend(next: "Shoulders, arms and a long walk")
            .dynamicTypeSize(.accessibility3)
    }
    .padding()
    .background(Theme.background)
}
