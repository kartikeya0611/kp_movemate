import SwiftUI
import WorkoutCore

/// An exercise's drawing that turns from grey to orange as its sets are ticked: the grey body with the lit one over
/// it, both finished pictures, so only the opacity moves. Without a known target it is the exercise's icon.
struct SetProgressPicture: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let exercise: Exercise?
    /// 0...1, from `WorkoutSummary.tickedShare`.
    let share: Double
    let size: CGFloat
    /// Brightens the muscles while true. The workout screen turns it on for a moment and off again.
    var flashes = false

    var body: some View {
        ExerciseTile(exercise: exercise, size: size, iconColor: isCardioDone ? Theme.accent : Theme.secondaryText) { parts in
            ZStack {
                drawing(of: [], placedFor: parts)
                drawing(of: parts, placedFor: parts)
                    .opacity(share)
                // Only a finished exercise flashes, so the others don't need this picture.
                if share >= 1 {
                    drawing(of: parts, placedFor: parts, tint: .glow)
                        .opacity(flashes ? 1 : 0)
                }
            }
            // Another exercise in its place starts anew: its muscles must not light up with the old one's share.
            .id(parts)
            .transition(.identity)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.65), value: share)
            .animation(reduceMotion ? nil : .easeOut(duration: flashes ? 0.12 : 0.23), value: flashes)
        }
    }

    /// `lit` on the side and in the crop that show all of `parts`, so the grey and the lit picture lie on each other.
    private func drawing(
        of lit: Set<BodyPart>, placedFor parts: Set<BodyPart>, tint: BodyThumbnail.Tint = .accent
    ) -> some View {
        BodyThumbnail(
            parts: lit,
            side: BodyCrop.side(for: parts),
            crop: .best(for: parts),
            tint: tint,
            size: CGSize(width: size, height: size)
        )
    }

    /// Cardio trains no muscle of its own, so its icon says it.
    private var isCardioDone: Bool {
        guard let exercise, exercise.isAlive else { return false }
        return exercise.kind == .cardio && share >= 1
    }
}

#Preview("Tap to tick a set") {
    @Previewable @State var ticked = 0
    let items = PreviewPlan.day(named: "Pull").sortedExercises
    VStack(spacing: 24) {
        ForEach([88.0, 40], id: \.self) { size in
            HStack(spacing: 16) {
                ForEach([items.first, items.last], id: \.self) { item in
                    SetProgressPicture(
                        exercise: item?.exercise, share: Double(ticked) / 4, size: size, flashes: ticked == 4)
                }
                SetProgressPicture(exercise: nil, share: 0.5, size: size)
            }
        }
        Button("\(ticked) of 4") { ticked = (ticked + 1) % 5 }
    }
    .padding()
    .background(Theme.surface)
    .modelContainer(PreviewPlan.container)
}
