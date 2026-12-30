import SwiftUI
import WorkoutCore

/// The body from both sides, each part coloured by its own sets, and what the colours mean.
struct MuscleMapBody: View {
    /// Sets a week of every trained part.
    let perPart: [BodyPart: Double]
    /// What VoiceOver says for the two figures.
    let spoken: String
    let showsLegend: Bool

    @ScaledMetric(relativeTo: .subheadline) private var markSize = 12

    var body: some View {
        let colours = perPart.compactMapValues { SetShade.colour(step: MuscleSets.step($0)) }
        VStack(spacing: 8) {
            BodyPair(colours: colours)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
            if showsLegend {
                // A key to the colours; each row says its number, so VoiceOver has no use for it.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 22) { legend }
                    VStack(alignment: .leading, spacing: 8) { legend }
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.secondaryText)
                .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder private var legend: some View {
        entry("1–4 sets", SetShade.all[0])
        entry("5–7", SetShade.all[1])
        entry("8 or more", SetShade.all[2])
    }

    private func entry(_ text: LocalizedStringKey, _ colour: Color) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: markSize / 4)
                .fill(colour)
                .frame(width: markSize, height: markSize)
            Text(text)
        }
    }
}

#Preview {
    MuscleMapBody(
        perPart: [.upperChest: 9, .lowerChest: 5, .lats: 10, .sideShoulder: 3, .upperCalf: 4, .lowerCalf: 4],
        spoken: "Trained this week: chest, side shoulder, lats, calves", showsLegend: true
    )
    .padding()
    .background(Theme.background)
}
