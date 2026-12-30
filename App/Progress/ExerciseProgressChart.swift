import Foundation
import SwiftUI
import WorkoutCore

/// One exercise's line, a sentence about it, and the two buttons that change it. Tapping a point shows
/// what was done that day in place of the sentence. Needs at least two sessions to draw.
struct ExerciseProgressChart: View {
    let progress: ExerciseProgress
    let now: Date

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
            ProgressLineChart(
                points: sessions.map {
                    .init(
                        id: $0.id, date: $0.date, height: line.height(of: $0),
                        spoken: line.result(of: $0, in: progress)
                    )
                },
                now: now,
                // Strength is an estimate, so it gets no scale.
                hasScale: line != .strength,
                selectedID: selected?.id,
                select: { selectedID = $0 }
            )
            Text(selected.map { result(of: $0, line) } ?? line.caption)
                .font(.footnote)
                .foregroundStyle(selected == nil ? Theme.secondaryText : .primary)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { buttons(choices, selected: line) }
                VStack(alignment: .leading, spacing: 0) { buttons(choices, selected: line) }
            }
        }
    }

    /// "24 Dec · 55 kg × 11".
    private func result(of session: ExerciseProgress.Session, _ line: ProgressChartLine) -> String {
        "\(ProgressFormat.day(session.date, now: now)) · \(line.result(of: session, in: progress))"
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
}
