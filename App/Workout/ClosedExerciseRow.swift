import SwiftUI
import WorkoutCore

/// An exercise closed to one line on the live workout screen: "Lat Pulldown 0/3", or "3/3 ✓" once finished.
/// Tap it to open the exercise; tap its drawing to see how to do it. With very large text the name goes below.
struct ClosedExerciseRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let pictureSize: CGFloat = 40

    let item: WorkoutExercise
    /// Brightens the drawing while true.
    var flashes = false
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
        let name = exercise?.name ?? String(localized: "Exercise")
        // The open button is the whole row's background. What is drawn on top lets taps through to it,
        // except the picture.
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        picture
                        Spacer(minLength: 0)
                        progress(counts.done, of: counts.total, isComplete: isComplete)
                    }
                    nameText(name, isComplete: isComplete)
                }
            } else {
                HStack(spacing: 12) {
                    picture
                    nameText(name, isComplete: isComplete)
                    progress(counts.done, of: counts.total, isComplete: isComplete)
                }
            }
        }
        .padding(.vertical, 9)
        .padding(.leading, 9)
        .padding(.trailing, 14)
        .background {
            Button(action: open) {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Theme.surface)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(name)
            .accessibilityValue("\(counts.done) of \(counts.total) sets done")
            .accessibilityHint("Shows the sets")
        }
    }

    /// Nil when it was deleted from the library.
    private var exercise: Exercise? {
        item.exercise.flatMap { $0.isAlive ? $0 : nil }
    }

    @ViewBuilder private var picture: some View {
        if let exercise {
            ExerciseDemoPicture(
                exercise: exercise, size: Self.pictureSize, share: WorkoutSummary.tickedShare(item), flashes: flashes
            ) { showDemo(exercise) }
        } else {
            ExerciseTargetPicture(exercise: nil, size: Self.pictureSize)
                .allowsHitTesting(false)
        }
    }

    private func nameText(_ name: String, isComplete: Bool) -> some View {
        Text(name)
            .font(.headline)
            .foregroundStyle(isComplete ? Theme.secondaryText : Theme.bright)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func progress(_ done: Int, of total: Int, isComplete: Bool) -> some View {
        HStack(spacing: 10) {
            Text("\(done)/\(total)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
            if isComplete {
                Image(systemName: "checkmark")
                    .font(.headline)
                    .foregroundStyle(Theme.accent)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
