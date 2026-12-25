import SwiftUI
import WorkoutCore

/// An exercise's picture with the play mark. Tapping it shows how to do the exercise.
/// In a row whose own tap does something else, put it beside the row's button or link, not inside its label.
struct ExerciseDemoPicture: View {
    let exercise: Exercise
    let size: CGFloat
    let action: () -> Void

    var body: some View {
        // Makes the touch area at least 44 points without moving anything.
        let reach = max(0, (44 - size) / 2)
        Button(action: action) {
            ExerciseImage(exercise: exercise, size: size)
                .playMark(pictureSize: size)
                .padding(reach)
                .contentShape(.rect)
        }
        // In a list row, this keeps its tap and the row's tap apart.
        .buttonStyle(.borderless)
        .padding(-reach)
        .accessibilityLabel("How to do \(exercise.name)")
    }
}

#Preview {
    if let exercise = PreviewPlan.day(named: "Pull").sortedExercises.first?.exercise {
        ExerciseDemoPicture(exercise: exercise, size: 40) {}
            .padding()
    }
}
