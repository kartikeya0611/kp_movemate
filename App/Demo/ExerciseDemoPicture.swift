import SwiftUI
import WorkoutCore

/// An exercise's picture. Tapping it shows how to do the exercise.
/// In a row whose own tap does something else, put it beside the row's button or link, not inside its label.
struct ExerciseDemoPicture: View {
    let exercise: Exercise
    let size: CGFloat
    /// In a workout, how much of the exercise is done: its drawing fills by it. Otherwise nil, for the drawing with
    /// the play mark.
    var share: Double?
    /// See `SetProgressPicture`.
    var flashes = false
    let action: () -> Void

    var body: some View {
        // SwiftUI can re-run a row on its own after its exercise was deleted.
        if exercise.isAlive {
            // Makes the touch area at least 44 points without moving anything.
            let reach = max(0, (44 - size) / 2)
            Button(action: action) {
                picture
                    .padding(reach)
                    .contentShape(.rect)
            }
            // In a list row, this keeps its tap and the row's tap apart.
            .buttonStyle(.borderless)
            .padding(-reach)
            .accessibilityLabel("How to do \(exercise.name)")
        }
    }

    @ViewBuilder private var picture: some View {
        if let share {
            SetProgressPicture(exercise: exercise, share: share, size: size, flashes: flashes)
        } else {
            ExerciseTargetPicture(exercise: exercise, size: size)
                .playMark(pictureSize: size)
        }
    }
}

#Preview {
    if let exercise = PreviewPlan.day(named: "Pull").sortedExercises.first?.exercise {
        HStack(spacing: 24) {
            ExerciseDemoPicture(exercise: exercise, size: 40) {}
            ExerciseDemoPicture(exercise: exercise, size: 40, share: 0.5) {}
        }
        .padding()
    }
}
