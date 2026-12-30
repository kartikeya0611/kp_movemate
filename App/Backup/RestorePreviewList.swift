import SwiftUI
import WorkoutCore

/// What is in the backup that would be restored.
struct RestorePreviewList: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let summary: RestoreSummary
    /// Whether none newer is known, not even one that has just arrived.
    let isNewest: Bool
    let hasNewer: Bool
    let hasOlder: Bool
    let showNewest: () -> Void
    let restore: () -> Void
    let showOlder: () -> Void

    var body: some View {
        List {
            if hasNewer {
                Section {
                    arrivalLayout {
                        Text("A newer backup has arrived.")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("Show", action: showNewest)
                            .buttonStyle(.borderless)
                            .bold()
                            .tint(Theme.accent)
                    }
                }
                .cardRows()
            }

            Section {
                LabeledContent {
                    Text(summary.date)
                        .foregroundStyle(Theme.secondaryText)
                } label: {
                    Text(isNewest ? "Newest backup" : "Backup")
                        .bold()
                }
                .accessibilityElement(children: .combine)
                row("Workouts", summary.workouts)
                row("Last workout", summary.lastWorkout)
                row("Plan days", summary.planDays)
                row("Body weights", summary.bodyWeights)
            } footer: {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(summary.notes, id: \.self) { note in
                        Text(note)
                            .foregroundStyle(Theme.bright)
                    }
                    Text(RestoreText.mayStillArrive)
                }
                .foregroundStyle(Theme.secondaryText)
            }
            .cardRows()

            Section {
                VStack(spacing: 8) {
                    AccentButton(title: "Restore", action: restore)
                    if hasOlder {
                        AccentTextButton(title: "Older backups", action: showOlder)
                    }
                }
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
    }

    /// With very large text the button stands below the words.
    private var arrivalLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout())
    }

    private func row(_ name: LocalizedStringKey, _ value: String) -> some View {
        ValueRow(name, value: value)
            .accessibilityElement(children: .combine)
    }
}
