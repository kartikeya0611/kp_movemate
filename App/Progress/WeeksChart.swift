import Charts
import SwiftUI
import WorkoutCore

/// "Workouts per week": a bar for each of the last 8 weeks, this week orange and the others grey.
struct WeeksChart: View {
    private static let earlierBar = Color(red: 0x43 / 255, green: 0x4E / 255, blue: 0x5B / 255)

    /// Oldest first; the last is this week.
    let weeks: [ProgressOverview.Week]
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Workouts per week")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            chart
        }
        .padding(14)
        .background(Theme.surface, in: .rect(cornerRadius: 16))
    }

    private var chart: some View {
        let last = weeks.count - 1
        // Room above the highest bar for its number. A single workout stays a low bar.
        let top = 1.25 * Double(max(5, weeks.map(\.workoutCount).max() ?? 0))
        return Chart {
            ForEach(weeks.enumerated(), id: \.element.id) { index, week in
                if week.workoutCount > 0 {
                    BarMark(
                        x: .value("Week", Double(index)),
                        y: .value("Workouts", week.workoutCount),
                        width: .fixed(32)
                    )
                    .foregroundStyle(index == last ? Theme.accent : Self.earlierBar)
                    .clipShape(.rect(cornerRadius: 7))
                    .annotation(position: .top, spacing: 3) {
                        Text(week.workoutCount, format: .number)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(index == last ? .white : Theme.secondaryText)
                    }
                }
            }
        }
        .chartXScale(domain: -0.5...(Double(last) + 0.5))
        .chartYScale(domain: 0...top)
        .chartYAxis(.hidden)
        .chartXAxis {
            // "This week" ends at the right edge.
            AxisMarks(values: [Double(last) + 0.4]) { _ in
                AxisValueLabel(anchor: .topTrailing, collisionResolution: .disabled) {
                    Text("This week")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
            }
            if let first = weeks.firstIndex(where: { $0.workoutCount > 0 }), first < last {
                // Last week's bar is so close to "This week" that its date has to end under the bar.
                let isNextToLast = first == last - 1
                AxisMarks(values: [Double(first) - (isNextToLast ? 0.15 : 0.4)]) { _ in
                    AxisValueLabel(
                        anchor: isNextToLast ? .topTrailing : .topLeading, collisionResolution: .disabled
                    ) {
                        Text(ProgressFormat.axisDay(
                            weeks[first].start, in: weeks[first].start...weeks[last].start, now: now
                        ))
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
            }
        }
        .frame(height: 130)
        // Larger labels would overlap in this width. VoiceOver reads every week instead.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityRepresentation {
            HStack(spacing: 0) {
                ForEach(weeks) { week in
                    Text(spoken(week))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    /// "Week of 7 December, 4 workouts".
    private func spoken(_ week: ProgressOverview.Week) -> String {
        let count = week.workoutCount == 1 ? "1 workout" : "\(week.workoutCount) workouts"
        return "Week of \(ProgressFormat.spokenDay(week.start, now: now)), \(count)"
    }
}
