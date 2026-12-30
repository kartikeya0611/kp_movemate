import SwiftUI
import WorkoutCore

/// The small tile of an exercise in lists: `drawing` gets the parts the exercise trains, and isn't asked when an icon is shown instead.
struct ExerciseTile<Drawing: View>: View {
    let exercise: Exercise?
    let size: CGFloat
    var iconColor = Theme.secondaryText
    @ViewBuilder let drawing: (Set<BodyPart>) -> Drawing

    var body: some View {
        ZStack {
            Theme.control
            if let exercise, exercise.isAlive {
                let parts = BodyLibrary.targets.target(for: exercise).parts
                if parts.isEmpty || BodyLibrary.drawing == nil {
                    symbol(EquipmentSymbol.name(for: exercise.equipment))
                } else {
                    drawing(parts)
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
            .foregroundStyle(iconColor)
    }
}
