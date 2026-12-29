import SwiftUI
import WorkoutCore

/// An exercise closed to one line on the live workout screen: "Lat Pulldown 0/3", or "3/3 ✓" once finished.
/// Tap it to open the exercise; tap its picture to see how to do it.
struct ClosedExerciseRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let item: WorkoutExercise
    let open: () -> Void
    let showDemo: (Exercise) -> Void

    var body: some View {
        // Removed a moment ago: SwiftUI may render this row once more; read nothing from it.
        if item.isAlive {
            content
        }
    }

    private var content: some View {
        let counts = WorkoutSummary.setCounts(item)
        let isComplete = WorkoutSummary.isComplete(item)
        let name = item.exercise?.name ?? String(localized: "Exercise")
        // The open button is the whole row's background. What is drawn on top lets taps through to it,
        // except the picture.
        return HStack(spacing: 11) {
            if let exercise = item.exercise {
                ExerciseDemoPicture(exercise: exercise, size: 28) { showDemo(exercise) }
            } else {
                ExerciseImage(exercise: nil, size: 28)
                    .allowsHitTesting(false)
            }
            HStack(spacing: 8) {
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isComplete ? .secondary : .primary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(counts.done)/\(counts.total)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                if isComplete {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Theme.accent)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .padding(10)
        .background {
            Button(action: open) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Theme.surface.opacity(0.7))
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(name)
            .accessibilityValue("\(counts.done) of \(counts.total) sets done")
            .accessibilityHint("Shows the sets")
        }
    }
}

#Preview {
    VStack {
        ForEach(PreviewPlan.finishedWorkout().sortedExercises.prefix(2)) { item in
            ClosedExerciseRow(item: item, open: {}, showDemo: { _ in })
        }
        ForEach(PreviewPlan.startedWorkout().sortedExercises.suffix(2)) { item in
            ClosedExerciseRow(item: item, open: {}, showDemo: { _ in })
        }
    }
    .padding()
    .modelContainer(PreviewPlan.container)
}
