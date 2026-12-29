import SwiftUI
import WorkoutCore

/// What an exercise trains, on a small tile, or its equipment icon when that isn't known or can't be drawn.
/// With no exercise (a row whose exercise was deleted) it shows a question mark.
/// Hidden from VoiceOver, because the target is written beside it.
struct ExerciseTargetPicture: View {
    let exercise: Exercise?
    var size: CGFloat = 52

    var body: some View {
        ZStack {
            Theme.control
            if let exercise, exercise.isAlive {
                let parts = BodyLibrary.targets.target(for: exercise).parts
                if parts.isEmpty || BodyLibrary.drawing == nil {
                    symbol(EquipmentSymbol.name(for: exercise.equipment))
                } else {
                    BodyThumbnail(
                        parts: parts,
                        side: BodyCrop.side(for: parts),
                        crop: .best(for: parts),
                        size: CGSize(width: size, height: size)
                    )
                }
            } else {
                symbol("questionmark")
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size * 12 / 52))
        .accessibilityHidden(true)
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: size * 0.4))
            .foregroundStyle(Theme.secondaryText)
    }
}
