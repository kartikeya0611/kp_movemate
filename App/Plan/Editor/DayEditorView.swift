import SwiftData
import SwiftUI
import WorkoutCore

/// Edits one plan day: its name, and its exercises (add, remove, reorder, or tap one to change its targets).
/// Tapping a row pushes a `PlanExercise`; the navigation stack it sits in decides what that opens.
/// A row's picture shows how to do the exercise. With very large text it goes above the words.
struct DayEditorView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let day: PlanDay
    @State private var addingExercise = false
    @State private var demo: ExerciseDemo?

    private static let pictureSize = 40.0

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
                    .foregroundStyle(Theme.secondaryText)
            }
            .cardRows()

            Section {
                ForEach(day.livingExercises) { item in
                    row(item)
                }
                .onMove(perform: move)
                Button("Add Exercise", systemImage: "plus") {
                    addingExercise = true
                }
            } header: {
                SectionTitle("Exercises")
            }
            .cardRows()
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
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 14))
        return NavigationLink(value: item) {
            layout {
                // Keeps the picture's place; the real one is on top of the link.
                Color.clear
                    .frame(width: Self.pictureSize, height: Self.pictureSize)
                VStack(alignment: .leading, spacing: 3) {
                    // SwiftUI can re-run a row on its own, without `body`'s check, after Remove has deleted it.
                    if item.isAlive {
                        Text(item.exercise?.name ?? "Unknown exercise")
                            .font(.headline)
                        Text(PlanSummary.setsLine(for: item))
                            .font(.subheadline)
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
            }
        }
        // On top of the link, not in its label, so the picture is a button of its own for taps and for VoiceOver.
        .overlay(alignment: isStacked ? .topLeading : .leading) {
            if item.isAlive {
                if let exercise = item.exercise {
                    ExerciseDemoPicture(exercise: exercise, size: Self.pictureSize) {
                        demo = ExerciseGuides.demo(for: exercise)
                    }
                } else {
                    ExerciseTargetPicture(exercise: nil, size: Self.pictureSize)
                        .allowsHitTesting(false)
                }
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
