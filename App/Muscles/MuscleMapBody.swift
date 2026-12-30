import SwiftUI
import WorkoutCore

/// The body from both sides, each part coloured by its own sets, and what the colours mean.
struct MuscleMapBody: View {
    /// Sets a week of every trained part.
    let perPart: [BodyPart: Double]
    /// What VoiceOver says for the two figures.
    let spoken: String
    let showsLegend: Bool

    /// 1 to 4 sets, 5 to 7, and 8 or more: `MuscleSets.step` 1, 2 and 3.
    private static let stepColours = [
        Color(red: 0x7A / 255, green: 0x3D / 255, blue: 0x28 / 255),
        Color(red: 0xBC / 255, green: 0x55 / 255, blue: 0x32 / 255),
        Theme.accent,
    ]

    @ScaledMetric(relativeTo: .subheadline) private var markSize = 12

    var body: some View {
        let colours = perPart.compactMapValues { sets in
            let step = MuscleSets.step(sets)
            return step > 0 ? Self.stepColours[step - 1] : nil
        }
        VStack(spacing: 8) {
            // Sized and overlapped as on the Plan tab.
            HStack(spacing: -56) {
                BodyView(side: .front, colours: colours)
                BodyView(side: .back, colours: colours)
            }
            .frame(height: 330)
            .padding(.horizontal, -40)
            .padding(.top, -16)
            .padding(.bottom, -23)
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
        entry("1–4 sets", Self.stepColours[0])
        entry("5–7", Self.stepColours[1])
        entry("8 or more", Self.stepColours[2])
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
