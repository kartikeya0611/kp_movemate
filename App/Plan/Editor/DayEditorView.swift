import SwiftData
import SwiftUI
import WorkoutCore

/// Edits one plan day: its name, and its exercises (add, remove, reorder, or tap one to change its targets).
/// Tapping a row pushes a `PlanExercise`; the navigation stack it sits in decides what that opens.
/// A row's ⓘ shows how to do the exercise.
struct DayEditorView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let day: PlanDay
    @State private var addingExercise = false
    @State private var demo: ExerciseDemo?
    /// About the width of the list's own arrow at the end of a row, so ⓘ sits just before it.
    @ScaledMetric private var arrowWidth = Self.smallestArrowWidth
    /// The arrow's width at the standard text size. It is assumed never to be smaller at larger sizes.
    private static let smallestArrowWidth = 20.0

    var body: some View {
        // The day may have been deleted a moment ago; SwiftUI can render this once more, so read nothing from it.
        if day.isAlive {
            content
        }
    }

    private var content: some View {
        List {
            Section {
                DayNameField(day: day)
            } footer: {
                Text("Muse matches days by name. If you rename a day, a Muse file with the old name adds it as a second day.")
            }
            .listRowBackground(Theme.surface)

            Section("Exercises") {
                ForEach(day.livingExercises) { item in
                    row(item)
                }
                .onMove(perform: move)
                Button("Add Exercise", systemImage: "plus") {
                    addingExercise = true
                }
            }
            .listRowBackground(Theme.surface)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Edit Day")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $addingExercise) {
            ExercisePickerSheet(title: "Add Exercise", pick: add)
        }
        .exerciseDemoSheet($demo)
    }

    private func row(_ item: PlanExercise) -> some View {
        NavigationLink(value: item) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    // SwiftUI can re-run a row on its own, without `body`'s check, after Remove has deleted it.
                    if item.isAlive {
                        Text(item.exercise?.name ?? "Unknown exercise")
                            .font(.headline)
                        Text(PlanSummary.setsLine(for: item))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                // Keeps the text clear of ⓘ at every text size. If the real arrow grows less than `arrowWidth`,
                // ⓘ sits further left by the difference, so that is kept free too.
                ExerciseInfoIcon()
                    .hidden()
                    .padding(.leading, max(0, arrowWidth - Self.smallestArrowWidth))
            }
        }
        // On top of the link, not in its label, so ⓘ is a button of its own for taps and for VoiceOver.
        .overlay(alignment: .trailing) {
            if item.isAlive, let exercise = item.exercise {
                ExerciseInfoButton(name: exercise.name) {
                    demo = ExerciseGuides.demo(for: exercise)
                }
                .padding(.trailing, arrowWidth)
            }
        }
        .swipeActions {
            Button("Remove", systemImage: "trash", role: .destructive) {
                remove(item)
            }
        }
    }

    // MARK: - Actions

    private func move(from source: IndexSet, to destination: Int) {
        guard day.isAlive else { return }
        var items = day.livingExercises
        items.move(fromOffsets: source, toOffset: destination)
        do {
            try PlanEditor.setExerciseOrder(items, in: modelContext)
        } catch {
            appState.report(error, while: "reorder the exercises")
        }
    }

    private func remove(_ item: PlanExercise) {
        guard item.isAlive else { return }
        do {
            try PlanEditor.remove(item, in: modelContext)
        } catch {
            appState.report(error, while: "remove the exercise")
        }
    }

    private func add(_ exercise: Exercise) {
        guard day.isAlive else { return }
        do {
            try PlanEditor.addExercise(exercise, to: day, in: modelContext)
        } catch {
            appState.report(error, while: "add the exercise")
        }
    }
}

#Preview {
    NavigationStack {
        DayEditorView(day: PreviewPlan.day(named: "Pull"))
            .navigationDestination(for: PlanExercise.self) { item in
                PlanExerciseEditorView(item: item)
            }
    }
    .modelContainer(PreviewPlan.container)
    .environment(AppState())
}
