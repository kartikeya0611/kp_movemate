import SwiftUI
import WorkoutCore

/// The change list of one update from Muse, in the import preview's wording: a section per day, then the
/// exercise library and the days that stayed the same.
struct PlanUpdateSections: View {
    let update: MusePlanUpdate
    let showsDate: Bool

    var body: some View {
        if showsDate {
            // Only a heading, for all the sections after it.
            Section {
            } header: {
                Text(MuseText.received(update.receivedAt, now: .now))
                    .textCase(nil)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        days(update.addedDays, note: "New day")
        days(update.changedDays)
        if !update.libraryLines.isEmpty {
            section("Exercise library", lines: update.libraryLines)
        }
        if let unchanged = MuseText.unchanged(update.unchangedDays) {
            Section {
                Text(unchanged)
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
            }
            .listRowBackground(Color.clear)
        }
    }

    private func days(_ days: [PlanImportPreview.Day], note: String? = nil) -> some View {
        ForEach(days, id: \.name) { day in
            section(day.name, note: note, lines: day.lines)
        }
    }

    private func section(_ title: String, note: String? = nil, lines: [String]) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                if let note {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(Theme.secondaryText)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            // By position: a day can have the same line twice.
            ForEach(lines.enumerated(), id: \.offset) { _, line in
                Text(line)
                    .font(.subheadline)
                    .foregroundStyle(line.hasPrefix("+ ") ? Theme.accent : .primary)
            }
        }
        .cardRows()
    }
}
