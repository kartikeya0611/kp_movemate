import SwiftUI
import WorkoutCore

/// What a plan file would change, grouped by kind of change.
struct PlanPreviewList: View {
    let dayCount: Int
    let preview: PlanImportPreview
    @Binding var removeMissing: Bool

    var body: some View {
        List {
            Section {
                Text("Plan from Muse: \(dayCount) \(dayCount == 1 ? "day" : "days")")
                    .font(.title2.bold())
            }
            .listRowBackground(Color.clear)

            days("Added days", preview.addedDays)
            days("Changed days", preview.changedDays)

            if let order = preview.dayOrder {
                Section {
                    Text(order.joined(separator: ", "))
                } header: {
                    SectionTitle("New day order")
                }
                .cardRows()
            }

            if !preview.unchangedDays.isEmpty {
                Section {
                    DisclosureGroup("Unchanged days: \(preview.unchangedDays.count)") {
                        ForEach(preview.unchangedDays.enumerated(), id: \.offset) { _, name in
                            Text(name)
                        }
                    }
                }
                .cardRows()
            }

            if !preview.missingDays.isEmpty {
                missingSection
            }

            lines("Exercise library", preview.libraryLines)
            lines("Skipped", preview.skipped)
        }
        .scrollContentBackground(.hidden)
    }

    // MARK: - Sections

    @ViewBuilder private func days(_ title: LocalizedStringKey, _ days: [PlanImportPreview.Day]) -> some View {
        if !days.isEmpty {
            Section {
                ForEach(days.enumerated(), id: \.offset) { _, day in
                    DisclosureGroup(day.name) {
                        ForEach(day.lines.enumerated(), id: \.offset) { _, line in
                            Text(line)
                                .font(.subheadline)
                        }
                    }
                }
            } header: {
                SectionTitle(title)
            }
            .cardRows()
        }
    }

    private var missingSection: some View {
        Section {
            ForEach(preview.missingDays.enumerated(), id: \.offset) { _, day in
                ValueRow(verbatim: day.name, value: pastWorkouts(day.linkedWorkouts))
            }
            if let hint = preview.renameHint {
                Label(hint, systemImage: "lightbulb")
                    .font(.subheadline)
            }
            // A file with no days would remove the whole plan, and a plan import has no Undo.
            if dayCount == 0 {
                Text("This file has no days, so your days are kept.")
                    .font(.subheadline)
            } else {
                Toggle("Also remove these days", isOn: $removeMissing)
                if removeMissing {
                    Label(removalWarning, systemImage: "trash")
                        .foregroundStyle(.red)
                }
            }
        } header: {
            SectionTitle("Not in this file")
        }
        .cardRows()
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

    // MARK: - Wording

    private var removalWarning: String {
        let names = preview.missingDays.map(\.name).joined(separator: ", ")
        let linked = preview.missingDays.reduce(0) { $0 + $1.linkedWorkouts }
        let effect = switch linked {
        case 0: "No past workouts are linked to them."
        case 1: "1 past workout loses its day link (its sets are kept)."
        default: "\(linked) past workouts lose their day link (their sets are kept)."
        }
        return "Will remove: \(names). \(effect)"
    }

    private func pastWorkouts(_ count: Int) -> String {
        count == 1 ? "1 past workout" : "\(count) past workouts"
    }
}
