import SwiftData
import SwiftUI
import WorkoutCore

/// A finished workout, read-only: date, start time, duration and volume, then every exercise and its rows.
/// ⋯ → Edit opens the workout screen in edit mode (changes save straight away); Delete asks first.
struct WorkoutDetailView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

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
                header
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

    private var header: some View {
        HStack(alignment: .top) {
            stat("Date", HistoryFormat.date(workout.startedAt, now: now))
            stat("Start", workout.startedAt.formatted(date: .omitted, time: .shortened))
            stat("Duration", HistoryFormat.duration(workout))
            stat("Volume", HistoryFormat.volume(workout))
        }
        .padding(12)
        .background(Theme.surface, in: .rect(cornerRadius: 16))
    }

    private func stat(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func exerciseSection(_ item: WorkoutExercise) -> some View {
        let kind = item.exercise?.kind ?? .strength
        return VStack(alignment: .leading, spacing: 6) {
            exerciseHeader(item.exercise)
                .font(.headline)
                .padding(.bottom, 4)
            ForEach(item.sortedSets) { set in
                if set.isAlive {
                    setRow(set, kind: kind)
                }
            }
        }
        .padding(12)
        .background(Theme.surface.opacity(0.45), in: .rect(cornerRadius: 16))
    }

    /// Tapping the picture or the name shows how to do the exercise. One deleted from the library isn't tappable.
    @ViewBuilder
    private func exerciseHeader(_ exercise: Exercise?) -> some View {
        if let exercise {
            Button {
                appState.demo = ExerciseGuides.demo(for: exercise)
            } label: {
                HStack(spacing: 12) {
                    ExerciseImage(exercise: exercise, size: 32)
                        .playMark(pictureSize: 32)
                    Text(exercise.name)
                        .multilineTextAlignment(.leading)
                }
                // Makes the touch area at least 44 points high without moving anything.
                .padding(.vertical, 6)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.vertical, -6)
            .accessibilityHint("Shows how to do it")
        } else {
            HStack(spacing: 12) {
                ExerciseImage(exercise: nil, size: 32)
                Text("Exercise")
            }
        }
    }

    private func setRow(_ set: WorkoutSet, kind: ExerciseKind) -> some View {
        HStack {
            Text(WorkoutSession.setLabel(set))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(minWidth: 44, alignment: .leading)
            Text(HistoryFormat.values(of: set, kind: kind))
                .font(.subheadline.monospacedDigit())
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(Theme.surface, in: .rect(cornerRadius: 8))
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
