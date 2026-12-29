import SwiftUI
import WorkoutCore

/// The top of a plan day's screen: the body from both sides with what the whole day trains, beside the number of
/// exercises and sets and the time it takes. With very large text the numbers go below.
struct DayDetailHeader: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let day: PlanDay

    var body: some View {
        // Removed by a plan import a moment ago: SwiftUI may render this once more; read nothing from it.
        if day.isAlive {
            content
        }
    }

    private var content: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            bodies
            numbers
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var bodies: some View {
        let parts = TrainedParts.parts(of: day, targets: BodyLibrary.targets)
        // The drawings have empty margins. They overlap here and reach past their room, so that the figures get it.
        return HStack(spacing: -44) {
            BodyView(side: .front, lit: parts)
            BodyView(side: .back, lit: parts)
        }
        .frame(height: 230)
        .padding(.horizontal, -24)
        .padding(.vertical, -10)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel(parts: parts))
    }

    private var numbers: some View {
        let count = day.livingExercises.count
        // A day without exercises takes no time worth naming.
        let minutes = PlanSummary.estimatedMinutes(for: day)
        return VStack(alignment: .leading, spacing: 10) {
            DayNumber(title: "Exercises", value: "\(count)")
            DayNumber(title: "Sets", value: "\(PlanSummary.setCount(for: day))")
            if minutes > 0 {
                DayNumber(title: "Time", value: "\(minutes) min", spokenValue: "\(minutes) minutes")
            }
        }
        .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: false)
    }

    /// "Day 3 · Legs. Trains quads, glutes, calves".
    private func spokenLabel(parts: Set<BodyPart>) -> String {
        let name = String(localized: "Day \(day.sortOrder) · \(day.name)")
        guard !parts.isEmpty else { return name }
        return String(localized: "\(name). Trains \(Muscle.words(for: parts))")
    }
}

/// One number of the header with its title above.
private struct DayNumber: View {
    let title: String
    let value: String
    /// What VoiceOver says instead of `value`.
    var spokenValue: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
            Text(value)
                .font(.title2.bold().monospacedDigit())
                .foregroundStyle(Theme.bright)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(spokenValue ?? value)
    }
}

#Preview("Legs") {
    DayDetailHeader(day: PreviewPlan.day(named: "Legs"))
        .padding()
        .background(Theme.background)
        .modelContainer(PreviewPlan.container)
}
