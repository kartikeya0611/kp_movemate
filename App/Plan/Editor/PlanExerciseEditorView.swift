import SwiftData
import SwiftUI
import WorkoutCore

/// Edits one exercise's targets in a plan day: sets, rep range and rest. Each tap saves straight away.
/// A value from Muse outside the editor's limits is shown as it is, and only changes when its own stepper is tapped.
struct PlanExerciseEditorView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let item: PlanExercise

    var body: some View {
        // The row may have been deleted a moment ago; SwiftUI can render this once more, so read nothing from it.
        if item.isAlive {
            content
        }
    }

    private var content: some View {
        List {
            Section {
                stepper("Sets", value: item.targetSets, in: PlanLimits.sets) {
                    try PlanEditor.setSets($0, for: item, in: modelContext)
                }
                if item.exercise?.kind != .cardio {
                    repRange
                }
                stepper("Rest", value: item.restSeconds, in: PlanLimits.restSeconds, step: PlanLimits.restStep,
                        shownAs: PlanSummary.formatRest) {
                    try PlanEditor.setRest(seconds: $0, for: item, in: modelContext)
                }
            }
            .listRowBackground(Theme.surface)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle(item.exercise?.name ?? "Unknown exercise")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Two steppers, or a button when the exercise has no rep range. If only one end is set, both show it.
    @ViewBuilder private var repRange: some View {
        if let low = item.repRangeLow ?? item.repRangeHigh, let high = item.repRangeHigh ?? item.repRangeLow {
            stepper("Lowest reps", value: low, in: PlanLimits.reps) {
                try PlanEditor.setLowestReps($0, for: item, in: modelContext)
            }
            stepper("Highest reps", value: high, in: PlanLimits.reps) {
                try PlanEditor.setHighestReps($0, for: item, in: modelContext)
            }
        } else {
            Button("Add Rep Range", systemImage: "plus") {
                save { try PlanEditor.addRepRange(to: item, in: modelContext) }
            }
        }
    }

    /// A stepper that only calls `set` when tapped, so showing an unusual value never changes it.
    /// A tap goes to the next multiple of `step`: rest 1:40 becomes 1:45 or 1:30. The setter keeps it within the limits.
    private func stepper(
        _ title: LocalizedStringKey, value: Int, in limits: ClosedRange<Int>, step: Int = 1,
        shownAs format: (Int) -> String = { "\($0)" }, set: @escaping (Int) throws -> Void
    ) -> some View {
        // No action turns that half of the stepper off.
        let increase = { save { try set((value / step + 1) * step) } }
        let decrease = { save { try set((value - 1) / step * step) } }
        return Stepper(
            onIncrement: value < limits.upperBound ? increase : nil,
            onDecrement: value > limits.lowerBound ? decrease : nil
        ) {
            LabeledContent(title, value: format(value))
        }
    }

    private func save(_ change: () throws -> Void) {
        guard item.isAlive else { return }
        do {
            try change()
        } catch {
            appState.report(error, while: "save the exercise's targets")
        }
    }
}

#Preview("Strength") {
    NavigationStack {
        PlanExerciseEditorView(item: PreviewPlan.day(named: "Pull").sortedExercises[0])
    }
    .modelContainer(PreviewPlan.container)
    .environment(AppState())
}
