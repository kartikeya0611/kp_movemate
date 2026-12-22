import SwiftUI
import WorkoutCore

/// `ExerciseImage` shrunk to a small square (32 pt by default) for the workout list and picker.
struct ExerciseThumbnail: View {
    let exercise: Exercise
    var size: CGFloat = 32

    var body: some View {
        // ExerciseImage is drawn at 52 pt; scale it down rather than changing it (Task 11 adds a size).
        ExerciseImage(exercise: exercise)
            .scaleEffect(size / 52)
            .frame(width: size, height: size)
    }
}
