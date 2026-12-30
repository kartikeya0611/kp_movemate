import SwiftUI
import WorkoutCore

/// What a history file would add, and what it would leave out and why.
struct HistoryPreviewList: View {
    let workoutCount: Int
    let preview: HistoryImportPreview

    var body: some View {
        List {
            Section {
                Text("History: \(workoutCount) \(workoutCount == 1 ? "workout" : "workouts")")
                    .font(.title2.bold())
            }
            .listRowBackground(Color.clear)

            rows("Will add", preview.willAdd)
            lines("Same day", preview.sameDayNotes)
            lines("New exercises", preview.newExercises)
            rows("Already imported", preview.alreadyImported)
            lines("Skipped", preview.skipped)
        }
        .scrollContentBackground(.hidden)
    }

    // MARK: - Sections

    @ViewBuilder private func rows(_ title: LocalizedStringKey, _ rows: [HistoryImportPreview.Row]) -> some View {
        if !rows.isEmpty {
            Section {
                ForEach(rows.enumerated(), id: \.offset) { _, row in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.title)
                            .font(.headline)
                        Text("\(date(row.date)) · \(row.setCount) \(row.setCount == 1 ? "set" : "sets") · \(row.source)")
                            .font(.subheadline)
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                SectionTitle(title)
            }
            .cardRows()
        }
    }

    @ViewBuilder private func lines(_ title: LocalizedStringKey, _ lines: [String]) -> some View {
        if !lines.isEmpty {
            Section {
                ForEach(lines.enumerated(), id: \.offset) { _, line in
                    Text(line)
                }
            } header: {
                SectionTitle(title)
            }
            .cardRows()
        }
    }

    /// The file's `yyyy-MM-dd` as "Mon 2 Mar 2026"; shown as written if it can't be read.
    private func date(_ text: String) -> String {
        let style = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
        guard let date = try? style.parse(text) else { return text }
        return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year())
    }
}
