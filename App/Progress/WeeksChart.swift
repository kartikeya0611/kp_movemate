import Charts
import SwiftUI
import WorkoutCore

/// "Workouts per week": a bar for each of the last 8 weeks, this week brightest.
struct WeeksChart: View {
    /// Oldest first; the last is this week.
    let weeks: [ProgressOverview.Week]
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Workouts per week")
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
            chart
                .padding(14)
                .background(Theme.surface, in: .rect(cornerRadius: 16))
        }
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
                        width: .fixed(22)
                    )
                    .foregroundStyle(index == last ? Theme.accent : Theme.accent.opacity(0.5))
                    .clipShape(.rect(topLeadingRadius: 4, topTrailingRadius: 4))
                    .annotation(position: .top, spacing: 3) {
                        Text(week.workoutCount, format: .number)
                            .font(.caption.weight(.semibold))
                    }
                }
            }
            RuleMark(y: .value("Workouts", 0))
                .foregroundStyle(.white.opacity(0.16))
                .lineStyle(StrokeStyle(lineWidth: 1))
        }
        .chartXScale(domain: -0.5...(Double(last) + 0.5))
        .chartYScale(domain: 0...top)
        .chartYAxis(.hidden)
        .chartXAxis {
            // "This week" ends at the right edge.
            AxisMarks(values: [Double(last) + 0.5]) { _ in
                AxisValueLabel(anchor: .topTrailing, collisionResolution: .disabled) {
                    Text("This week")
                        .font(.caption)
                }
            }
            if let first = weeks.firstIndex(where: { $0.workoutCount > 0 }), first < last {
                // Last week's bar is so close to "This week" that its date has to end under the bar.
                let isNextToLast = first == last - 1
                AxisMarks(values: [Double(first) - (isNextToLast ? 0.1 : 0.3)]) { _ in
                    AxisValueLabel(
                        anchor: isNextToLast ? .topTrailing : .topLeading, collisionResolution: .disabled
                    ) {
                        Text(ProgressFormat.axisDay(
                            weeks[first].start, in: weeks[first].start...weeks[last].start, now: now
                        ))
                            .font(.caption)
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
