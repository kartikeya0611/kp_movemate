import Charts
import SwiftUI
import WorkoutCore

/// One exercise's line, a sentence about it, and the two buttons that change it. Tapping a point shows
/// what was done that day in place of the sentence. Needs at least two sessions to draw.
struct ExerciseProgressChart: View {
    let progress: ExerciseProgress

    /// The button tapped last; nil at first.
    @State private var tappedLine: ProgressChartLine?
    /// Where the chart was tapped; the nearest session is the selected one.
    @State private var tappedDate: Date?

    var body: some View {
        let choices = ProgressChartLine.choices(for: progress.measure)
        // The choices change if the exercise gets its first weight while this screen is open.
        let line = choices.first { $0 == tappedLine } ?? choices[0]
        let sessions = progress.chartSessions
        let selected = tappedDate.flatMap { Self.nearest(to: $0, in: sessions) }
        VStack(alignment: .leading, spacing: 8) {
            chart(line, sessions: sessions, selected: selected)
            Text(selected.map { "\(ProgressFormat.day($0.date)) · \(line.result(of: $0, in: progress))" } ?? line.caption)
                .font(.footnote)
                .foregroundStyle(selected == nil ? .secondary : .primary)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { buttons(choices, selected: line) }
                VStack(alignment: .leading, spacing: 0) { buttons(choices, selected: line) }
            }
        }
    }

    private func chart(
        _ line: ProgressChartLine, sessions: [ExerciseProgress.Session], selected: ExerciseProgress.Session?
    ) -> some View {
        let heights = sessions.map(line.height)
        // Strength is an estimate, so it gets no scale.
        let ticks = line == .strength ? [] : ChartTicks.values(for: heights)
        let bottom = ticks.first ?? (heights.min() ?? 0) - 1
        let top = ticks.last ?? (heights.max() ?? 0) + 1
        let start = sessions.first?.date ?? .now
        let end = sessions.last?.date ?? .now
        return Chart {
            if ticks.isEmpty {
                RuleMark(y: .value("Baseline", bottom))
                    .foregroundStyle(.white.opacity(0.16))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
            ForEach(sessions) { session in
                LineMark(x: .value("Date", session.date), y: .value(line.title, line.height(of: session)))
                    .lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round))
                PointMark(x: .value("Date", session.date), y: .value(line.title, line.height(of: session)))
                    .symbolSize(session == selected ? 140 : 50)
            }
            .foregroundStyle(Theme.lime)
        }
        // A second at least, so that two workouts with the same start still make a scale.
        .chartXScale(domain: start...max(end, start.addingTimeInterval(1)), range: .plotDimension(padding: 8))
        .chartYScale(domain: bottom...top, range: .plotDimension(padding: 8))
        .chartXAxis {
            AxisMarks(values: [start, end]) { value in
                AxisValueLabel(
                    anchor: value.index == 0 ? .topLeading : .topTrailing, collisionResolution: .disabled
                ) {
                    Text(ProgressFormat.day(value.index == 0 ? start : end))
                        .font(.caption)
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: ticks) { _ in
                AxisGridLine()
                AxisValueLabel()
                    .font(.caption)
            }
        }
        .chartXSelection(value: $tappedDate)
        // In place of the standard gesture, which lets go of the point when the finger lifts.
        .chartGesture { chart in
            SpatialTapGesture().onEnded { chart.selectXValue(at: $0.location.x) }
        }
        .frame(height: 150)
        // Larger labels would overlap in this width. The same dates and results are in the list below.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        // Replaces what Swift Charts would speak, which includes the strength estimate.
        .accessibilityRepresentation {
            HStack(spacing: 0) {
                ForEach(sessions) { session in
                    Text("\(ProgressFormat.spokenDay(session.date)), \(line.result(of: session, in: progress))")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private func buttons(_ choices: [ProgressChartLine], selected: ProgressChartLine) -> some View {
        ForEach(choices, id: \.self) { choice in
            ProgressChip(title: choice.title, isSelected: choice == selected) { show(choice) }
        }
    }

    private func show(_ line: ProgressChartLine) {
        tappedLine = line
        tappedDate = nil
    }

    private static func nearest(
        to date: Date, in sessions: [ExerciseProgress.Session]
    ) -> ExerciseProgress.Session? {
        sessions.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
    }
}
