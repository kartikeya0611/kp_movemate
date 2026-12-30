import SwiftUI
import WorkoutCore

/// A muscle and its number of sets, with its parts below when they differ. No colour: the body colours each part by
/// its own sets, so a square here could disagree with it.
struct MuscleSetRow: View {
    let row: MuscleSets.Row
    /// Whether the numbers are a week's average, which VoiceOver has to say.
    let isAverage: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Divider()
                .padding(.bottom, 10)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(row.muscle.name)
                Spacer(minLength: 0)
                Text(Self.number(row.sets))
                    .monospacedDigit()
            }
            .font(.headline)
            .foregroundStyle(Theme.bright)
            if !row.parts.isEmpty {
                Text(partsLine.firstCapitalised)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
    }

    /// "upper 4, lower 4".
    private var partsLine: String {
        row.parts.map { "\($0.part.shortName) \(Self.number($0.sets))" }.joined(separator: ", ")
    }

    /// "Lats, 10 sets", "Calves, 8 sets, upper 4, lower 4", "Lats, 2.3 sets a week".
    private var spokenLabel: String {
        let sets = row.sets == 1 ? "1 set" : "\(Self.number(row.sets)) sets"
        let label = "\(row.muscle.name), \(sets)\(isAverage ? " a week" : "")"
        return row.parts.isEmpty ? label : "\(label), \(partsLine)"
    }

    /// At most one decimal, halves up as for the colour's step: "10", "2.3".
    private static func number(_ sets: Double) -> String {
        sets.formatted(.number.precision(.fractionLength(0...1)).rounded(rule: .toNearestOrAwayFromZero))
    }
}

extension String {
    /// The first letter as a capital, the rest as it is: "Upper back, lats".
    var firstCapitalised: String {
        prefix(1).uppercased() + dropFirst()
    }
}
