import SwiftUI
import WorkoutCore

/// What an exercise trains, on a small tile, or its equipment icon when that isn't known or can't be drawn.
/// With no exercise (a row whose exercise was deleted) it shows a question mark.
/// Hidden from VoiceOver, because the target is written beside it.
struct ExerciseTargetPicture: View {
    let exercise: Exercise?
    var size: CGFloat = 52

    var body: some View {
        ExerciseTile(exercise: exercise, size: size) { parts in
            BodyThumbnail(
                parts: parts,
                side: BodyCrop.side(for: parts),
                crop: .best(for: parts),
                size: CGSize(width: size, height: size)
            )
        }
    }
}
