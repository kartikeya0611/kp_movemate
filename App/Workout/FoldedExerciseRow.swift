import SwiftUI
import WorkoutCore

/// A finished exercise folded to one line: "Lat Pulldown ⓘ 3/3 ✓". Tap to open or fold it again; ⓘ shows how to do it.
struct FoldedExerciseRow: View {
    let item: WorkoutExercise
    let isExpanded: Bool
    let toggle: () -> Void
    let showDemo: (Exercise) -> Void

    var body: some View {
        // Removed a moment ago: SwiftUI may render this row once more; read nothing from it.
        if item.isAlive {
            content
        }
    }

    private var content: some View {
        // A left/right pair counts as one set.
        let count = item.sets.filter { $0.side != .left }.count
        let name = item.exercise?.name ?? String(localized: "Exercise")
        // The fold button is the whole row's background. What is drawn on top lets taps through to it, except ⓘ.
        return HStack(spacing: 8) {
            HStack(spacing: 8) {
                ExerciseImage(exercise: item.exercise, size: 28)
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            if let exercise = item.exercise {
                ExerciseInfoButton(name: exercise.name) { showDemo(exercise) }
                    // Its touch area reaches into the space around it, so the row stays as low as without it.
                    .padding(-8)
            }
            HStack(spacing: 8) {
                Text("\(count)/\(count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                Image(systemName: "checkmark")
                    .foregroundStyle(Theme.lime)
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .padding(10)
        .background {
            Button(action: toggle) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Theme.surface.opacity(0.7))
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(name), \(count)/\(count)")
            .accessibilityHint(isExpanded ? "Folds the exercise" : "Shows the sets")
        }
    }
}

#Preview {
    VStack {
        ForEach(PreviewPlan.finishedWorkout().sortedExercises.prefix(3)) { item in
            FoldedExerciseRow(item: item, isExpanded: false, toggle: {}, showDemo: { _ in })
        }
    }
    .padding()
    .modelContainer(PreviewPlan.container)
}
