import Charts
import SwiftUI
import WorkoutCore

/// An orange line with a point per date, as every Progress screen draws it. Needs at least two points.
struct ProgressLineChart: View {
    struct Point: Identifiable {
        let id: UUID
        let date: Date
        let height: Double
        /// What VoiceOver reads after the date.
        let spoken: String
    }

    /// Oldest first.
    let points: [Point]
    let now: Date
    /// Whether the heights are real numbers, to be read off a scale.
    var hasScale = true
    /// The point drawn larger.
    var selectedID: UUID?
    /// Called with the point nearest to a tap.
    var select: ((UUID) -> Void)?

    var body: some View {
        let heights = points.map(\.height)
        let ticks = hasScale ? ChartTicks.values(for: heights) : []
        let bottom = ticks.first ?? (heights.min() ?? 0) - 1
        let top = ticks.last ?? (heights.max() ?? 0) + 1
        let start = points.first?.date ?? now
        let end = points.last?.date ?? start
        let startText = ProgressFormat.axisDay(start, in: start...end, now: now)
        let endText = ProgressFormat.axisDay(end, in: start...end, now: now)
        Chart {
            if ticks.isEmpty {
                RuleMark(y: .value("Baseline", bottom))
                    .foregroundStyle(Theme.raised)
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
            ForEach(points) { point in
                LineMark(x: .value("Date", point.date), y: .value("Value", point.height))
                    .lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round))
                PointMark(x: .value("Date", point.date), y: .value("Value", point.height))
                    .symbolSize(point.id == selectedID ? 140 : 50)
            }
            .foregroundStyle(Theme.accent)
        }
        // A second at least, so that two points at the same time still make a scale.
        .chartXScale(domain: start...max(end, start.addingTimeInterval(1)), range: .plotDimension(padding: 8))
        .chartYScale(domain: bottom...top, range: .plotDimension(padding: 8))
        .chartXAxis {
            // Points on one day share one label.
            AxisMarks(values: startText == endText ? [start] : [start, end]) { value in
                AxisValueLabel(
                    anchor: value.index == 0 ? .topLeading : .topTrailing, collisionResolution: .disabled
                ) {
                    Text(value.index == 0 ? startText : endText)
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: ticks) { _ in
                AxisGridLine()
                    .foregroundStyle(Theme.raised)
                AxisValueLabel()
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        // Not `chartXSelection`, which lets go of the point when the finger lifts.
        .chartGesture { chart in
            SpatialTapGesture().onEnded { tap in
                guard let select, let date: Date = chart.value(atX: tap.location.x),
                      let nearest = nearest(to: date) else { return }
                select(nearest.id)
            }
        }
        .frame(height: 150)
        // Larger labels would overlap in this width. The same dates and results are in the list below.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        // Replaces what Swift Charts would speak, which includes heights that must not be shown.
        .accessibilityRepresentation {
            HStack(spacing: 0) {
                ForEach(points) { point in
                    Text("\(ProgressFormat.spokenDay(point.date, now: now)), \(point.spoken)")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private func nearest(to date: Date) -> Point? {
        points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
    }
}
