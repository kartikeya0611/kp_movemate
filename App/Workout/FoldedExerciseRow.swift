import SwiftUI
import WorkoutCore

/// A finished exercise folded to one line: "Lat Pulldown 3/3 ✓". Tap to open or fold it again.
struct FoldedExerciseRow: View {
    let item: WorkoutExercise
    let isExpanded: Bool
    let toggle: () -> Void

    var body: some View {
        // A left/right pair counts as one set.
        let count = item.sets.filter { $0.side != .left }.count
        Button(action: toggle) {
            HStack(spacing: 8) {
                if let exercise = item.exercise {
                    ExerciseThumbnail(exercise: exercise, size: 28)
                }
                Text(item.exercise?.name ?? "Exercise")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Text("\(count)/\(count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                Image(systemName: "checkmark")
                    .foregroundStyle(Theme.lime)
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(10)
            .background(Theme.surface.opacity(0.7), in: .rect(cornerRadius: 12))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(isExpanded ? "Folds the exercise" : "Shows the sets")
    }
}
