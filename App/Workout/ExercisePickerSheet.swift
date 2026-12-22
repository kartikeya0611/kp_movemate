import SwiftData
import SwiftUI
import WorkoutCore

/// Searchable list of the exercise library, used by "+ Add Exercise" and "Replace Exercise".
struct ExercisePickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var searchText = ""

    let title: LocalizedStringKey
    let pick: (Exercise) -> Void

    var body: some View {
        NavigationStack {
            List(filteredExercises) { exercise in
                Button {
                    dismiss()
                    pick(exercise)
                } label: {
                    HStack(spacing: 12) {
                        ExerciseThumbnail(exercise: exercise, size: 40)
                        Text(exercise.name)
                            .foregroundStyle(.primary)
                    }
                }
            }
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
                }
            }
        }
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
}
