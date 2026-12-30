import SwiftData
import SwiftUI
import WorkoutCore

/// A finished workout, read-only: what it trained, date, start time, duration and volume, then every exercise and its rows.
/// ⋯ → Edit opens the workout screen in edit mode (changes save straight away); Delete asks first.
struct WorkoutDetailView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let workout: Workout
    let now: Date

    @State private var confirmingDelete = false
    /// Set once the user confirms Delete; the workout is deleted after this screen has gone,
    /// because a view still reading a deleted model can crash.
    @State private var deleteOnDisappear = false

    var body: some View {
        // Undoing an import can delete this workout while this screen is still open in the Plan or History tab.
        if workout.isAlive {
            content
        } else {
            ContentUnavailableView("Workout Removed", systemImage: "trash")
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                WorkoutDetailHeader(workout: workout, now: now)
                ForEach(workout.sortedExercises) { item in
                    // SwiftUI can re-run a row on its own, without `body`'s check, after Undo has deleted it.
                    if item.isAlive {
                        exerciseSection(item)
                    }
                }
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle(workout.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("More", systemImage: "ellipsis") {
                    Button("Edit", systemImage: "pencil") {
                        appState.editingWorkout = workout
                    }
                    Button("Delete Workout", systemImage: "trash", role: .destructive) {
                        confirmingDelete = true
                    }
                }
                .tint(Theme.bright)
            }
        }
        // Attached outside the menu: a dialog attached to a button inside a toolbar menu never appears.
        .confirmationDialog("Delete this workout?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete Workout", role: .destructive) {
                deleteOnDisappear = true
                dismiss()
            }
        } message: {
            Text("Its sets are deleted too. This can't be undone.")
        }
        .onDisappear {
            if deleteOnDisappear { delete() }
        }
    }

    // MARK: - Pieces

    /// The exercise, then its rows with a thin line between them, on a card.
    private func exerciseSection(_ item: WorkoutExercise) -> some View {
        let kind = item.exercise?.kind ?? .strength
        return VStack(alignment: .leading, spacing: 0) {
            exerciseHeader(item.exercise)
                .font(.headline)
                .foregroundStyle(Theme.bright)
                .padding(.bottom, 8)
            ForEach(item.sortedSets) { set in
                if set.isAlive {
                    Hairline()
                    setRow(set, kind: kind)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: .rect(cornerRadius: 16))
    }

    /// Tapping the picture or the name shows how to do the exercise. One deleted from the library isn't tappable.
    @ViewBuilder
    private func exerciseHeader(_ exercise: Exercise?) -> some View {
        // With very large text the picture goes above the name, which then has the whole width.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        if let exercise {
            Button {
                appState.demo = ExerciseGuides.demo(for: exercise)
            } label: {
                layout {
                    ExerciseTargetPicture(exercise: exercise, size: 44)
                        .playMark(pictureSize: 44)
                    Text(exercise.name)
                        .multilineTextAlignment(.leading)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows how to do it")
        } else {
            layout {
                ExerciseTargetPicture(exercise: nil, size: 44)
                Text("Exercise")
            }
        }
    }

    private func setRow(_ set: WorkoutSet, kind: ExerciseKind) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(WorkoutSession.setLabel(set))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.secondaryText)
                .frame(minWidth: 44, alignment: .leading)
            Text(HistoryFormat.values(of: set, kind: kind))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(Theme.bright)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 9)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Actions

    private func delete() {
        if appState.historyFocus == .workout(workout) { appState.historyFocus = nil }
        modelContext.delete(workout)
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            appState.report(error, while: "delete the workout")
        }
    }
}

#Preview {
    NavigationStack {
        WorkoutDetailView(workout: PreviewPlan.finishedWorkout(), now: .now)
    }
    .modelContainer(PreviewPlan.container)
    .environment(AppState())
}
