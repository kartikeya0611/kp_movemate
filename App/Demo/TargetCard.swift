import SwiftUI
import WorkoutCore

/// What an exercise mainly trains, drawn and named, and the best done in it. Either part can be missing;
/// with neither there is no card. With very large text the words go below the drawing.
struct TargetCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Nil, or without parts and words, when the target isn't known.
    let target: MuscleTarget?
    /// "24 kg × 10" or "24 reps"; nil when there is none.
    let best: String?

    private static let drawingHeight: CGFloat = 150

    private var parts: Set<BodyPart> { target?.parts ?? [] }

    var body: some View {
        if !parts.isEmpty || target?.words != nil || best != nil {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(spacing: 14))
            layout {
                if !parts.isEmpty && BodyLibrary.drawing != nil {
                    drawings
                }
                words
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Theme.surface, in: .rect(cornerRadius: 14))
        }
    }

    /// One side, or both when the exercise trains muscles of the front and of the back, such as Leg Press.
    private var drawings: some View {
        let trainsBoth = Set(parts.map(\.mainSide)).count > 1
        let sides = trainsBoth ? BodySide.allCases : [BodyCrop.side(for: parts)]
        // At this size the core's close crop would show the arms cut off, so the whole torso is drawn instead.
        let closest = BodyCrop.best(for: parts)
        let crop = closest == .core ? .torso : closest
        // The legs' crop takes in the tips of the hands at its sides; this much of each side is cut away.
        let trim: CGFloat = crop == .legs ? 6 : 0
        let size = CGSize(
            width: (Self.drawingHeight * crop.rect.width / crop.rect.height).rounded(),
            height: Self.drawingHeight
        )
        return HStack(spacing: 8) {
            ForEach(sides, id: \.self) { side in
                BodyThumbnail(parts: parts, side: side, crop: crop, size: size)
                    .frame(width: size.width - 2 * trim)
                    .clipped()
            }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let words = target?.words {
                VStack(alignment: .leading, spacing: 2) {
                    title("Main target")
                    Text(words)
                        .font(.title3.bold())
                        .foregroundStyle(Theme.warm)
                }
            }
            if let best {
                VStack(alignment: .leading, spacing: 2) {
                    title("Your best")
                    Text(best)
                        .font(.headline.monospacedDigit())
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func title(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Theme.secondaryText)
    }
}

#Preview("One side, both sides, only a best") {
    let targets = BodyLibrary.targets
    VStack(spacing: 12) {
        TargetCard(target: targets.target(exercise: "Dumbbell Incline Bench Press", muscles: []), best: "24 kg × 10")
        TargetCard(target: targets.target(exercise: "Leg Press", muscles: []), best: "145 kg × 8")
        TargetCard(target: nil, best: "24 reps")
    }
    .padding()
    .background(Theme.background)
    .fontWidth(.condensed)
}
