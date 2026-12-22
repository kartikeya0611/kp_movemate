import SwiftUI
import WorkoutCore

/// One exercise in a day: picture, name, "per side" tag, sets line and notes.
struct ExerciseRow: View {
    let item: PlanExercise

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if let exercise = item.exercise {
                ExerciseImage(exercise: exercise)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.exercise?.name ?? "Unknown exercise")
                        .font(.headline)
                    if item.exercise?.isUnilateral == true {
                        Text("per side")
                            .font(.caption2.bold())
                            .foregroundStyle(Theme.lime)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .overlay {
                                RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.lime.opacity(0.6))
                            }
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
        .accessibilityElement(children: .combine)
    }
}
