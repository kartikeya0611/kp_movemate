import SwiftData
import SwiftUI
import WorkoutCore

/// Searchable list of the exercise library, used by "+ Add Exercise" and "Replace Exercise".
/// Tapping a row picks the exercise; its picture shows how to do it.
struct ExercisePickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var searchText = ""
    @State private var demo: ExerciseDemo?

    let title: LocalizedStringKey
    let pick: (Exercise) -> Void

    var body: some View {
        NavigationStack {
            List(filteredExercises) { exercise in
                HStack(spacing: 12) {
                    ExerciseTargetButton(exercise: exercise, size: 40) {
                        demo = ExerciseGuides.demo(for: exercise)
                    }
                    // The list gives this button every tap in the row that isn't on the picture.
                    Button {
                        dismiss()
                        pick(exercise)
                    } label: {
                        Text(exercise.name)
                            .font(.headline)
                            .foregroundStyle(Theme.bright)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .cardRows()
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .overlay {
                if filteredExercises.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                }
            }
            .searchable(text: $searchText, prompt: "Search exercises")
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                        .tint(Theme.bright)
                }
            }
        }
        .exerciseDemoSheet($demo)
    }

    private var filteredExercises: [Exercise] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return exercises }
        return exercises.filter { $0.name.localizedStandardContains(query) }
    }
}

#Preview {
    ExercisePickerSheet(title: "Add Exercise") { _ in }
        .modelContainer(PreviewPlan.container)
        .environment(AppState())
}
