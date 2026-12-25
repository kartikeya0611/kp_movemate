import Charts
import SwiftUI
import WorkoutCore

/// One exercise's line, a sentence about it, and the two buttons that change it. Tapping a point shows
/// what was done that day in place of the sentence. Needs at least two sessions to draw.
struct ExerciseProgressChart: View {
    let progress: ExerciseProgress

    /// The button tapped last; nil at first.
    @State private var tappedLine: ProgressChartLine?
    /// The session of the point tapped last. Kept by id, so nothing is selected once that session is gone.
    @State private var selectedID: UUID?

    var body: some View {
        let choices = ProgressChartLine.choices(for: progress.measure)
        // The choices change if the exercise gets its first weight while this screen is open.
        let line = choices.first { $0 == tappedLine } ?? choices[0]
        let sessions = progress.chartSessions
        let selected = sessions.first { $0.id == selectedID }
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
                    Text(ProgressFormat.axisDay(value.index == 0 ? start : end, in: start...end))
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
        // Not `chartXSelection`, which lets go of the point when the finger lifts.
        .chartGesture { chart in
            SpatialTapGesture().onEnded { tap in
                guard let date: Date = chart.value(atX: tap.location.x) else { return }
                selectedID = Self.nearest(to: date, in: sessions)?.id
            }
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
        selectedID = nil
    }

    private static func nearest(
        to date: Date, in sessions: [ExerciseProgress.Session]
    ) -> ExerciseProgress.Session? {
        sessions.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
    }
}
