import SwiftUI
import WorkoutCore

/// One exercise in a day: picture, name, "per side" tag, sets line and notes. Tap it to see how to do the exercise.
struct ExerciseRow: View {
    @Environment(AppState.self) private var appState

    let item: PlanExercise

    var body: some View {
        // Replaced by a plan import a moment ago: SwiftUI may render this row once more; read nothing from it.
        if item.isAlive {
            if let exercise = item.exercise {
                Button {
                    appState.demo = ExerciseGuides.demo(for: exercise)
                } label: {
                    content
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows how to do it")
            } else {
                content
            }
        }
    }

    private var content: some View {
        HStack(alignment: .top, spacing: 12) {
            ExerciseImage(exercise: item.exercise)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.exercise?.name ?? "Unknown exercise")
                        .font(.headline)
                    if item.exercise?.isUnilateral == true {
                        PerSideTag()
                    }
                }
                Text(PlanSummary.setsLine(for: item))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if item.exercise?.kind != .cardio, let notes = PlanSummary.displayNotes(item.notes) {
                    Text(notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .multilineTextAlignment(.leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
