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
    private static let spacing: CGFloat = 8
    /// Two drawings wider than this together leave the words no room beside them.
    private static let widestBesideWords: CGFloat = 180
    /// Fits inside the card on a 390-point-wide iPhone; two drawings that would be wider are drawn lower.
    private static let widestPair: CGFloat = 300

    private var parts: Set<BodyPart> { target?.parts ?? [] }

    var body: some View {
        if !parts.isEmpty || target?.words != nil || best != nil {
            let drawings = drawings
            // With very large text the drawings keep to the left, above the words. Two wide drawings, such as
            // two torsos, are centred above them.
            let isLarge = dynamicTypeSize.isAccessibilitySize
            let isWide = drawings.width > Self.widestBesideWords
            let layout = isLarge || isWide
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(spacing: 14))
            layout {
                if !drawings.sides.isEmpty {
                    HStack(spacing: Self.spacing) {
                        ForEach(drawings.sides, id: \.self) { side in
                            drawing(side, as: drawings)
                        }
                    }
                    .frame(maxWidth: isWide && !isLarge ? .infinity : nil)
                }
                words
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Theme.surface, in: .rect(cornerRadius: 14))
        }
    }

    private struct Drawings {
        let sides: [BodySide]
        let crop: BodyCrop
        let size: CGSize
        /// Cut away from the left and the right of each drawing.
        let trim: CGFloat
        /// Of all of them side by side.
        let width: CGFloat
    }

    /// One side, or both when the exercise trains muscles of the front and of the back, such as Leg Press.
    private var drawings: Drawings {
        let sides: [BodySide] = if parts.isEmpty || BodyLibrary.drawing == nil {
            []
        } else if Set(parts.map(\.mainSide)).count > 1 {
            BodySide.allCases
        } else {
            [BodyCrop.side(for: parts)]
        }
        // At this size the core's close crop would show the arms cut off, so the whole torso is drawn instead.
        let closest = BodyCrop.best(for: parts)
        let crop = closest == .core ? .torso : closest
        // The legs' crop takes in the tips of the hands at its sides.
        let trim: CGFloat = crop == .legs ? 6 : 0
        func size(height: CGFloat) -> CGSize {
            CGSize(width: (height * crop.rect.width / crop.rect.height).rounded(), height: height)
        }
        func width(height: CGFloat) -> CGFloat {
            (size(height: height).width - 2 * trim) * CGFloat(sides.count)
                + Self.spacing * CGFloat(max(0, sides.count - 1))
        }
        var height = Self.drawingHeight
        if sides.count > 1, width(height: height) > Self.widestPair {
            height = (height * Self.widestPair / width(height: height)).rounded(.down)
        }
        return Drawings(sides: sides, crop: crop, size: size(height: height), trim: trim, width: width(height: height))
    }

    private func drawing(_ side: BodySide, as drawings: Drawings) -> some View {
        // What is left of the hands after the trim sits in the legs' top corners, far from the figure.
        let corner: CGFloat = drawings.crop == .legs ? 12 : 0
        return BodyThumbnail(parts: parts, side: side, crop: drawings.crop, size: drawings.size)
            .frame(width: drawings.size.width - 2 * drawings.trim)
            .clipShape(.rect(topLeadingRadius: corner, topTrailingRadius: corner))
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
    .padding(16)
    .background(Theme.background)
    .fontWidth(.condensed)
}

/// Exercises that aren't in the list, known by their stored muscles only: two torsos.
private struct UnlistedCards: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                ForEach([["chest", "triceps"], ["shoulders"]], id: \.self) { muscles in
                    let target = BodyLibrary.targets.target(exercise: "Made Up", muscles: muscles)
                    TargetCard(target: target, best: "40 kg × 10")
                    TargetCard(target: target, best: nil)
                }
            }
            .padding(16)
        }
        .background(Theme.background)
        .fontWidth(.condensed)
    }
}

#Preview("Two torsos") {
    UnlistedCards()
}

#Preview("Two torsos, largest text") {
    UnlistedCards()
        .dynamicTypeSize(.accessibility5)
}

#Preview("Leg Press, largest text") {
    TargetCard(target: BodyLibrary.targets.target(exercise: "Leg Press", muscles: []), best: "145 kg × 8")
        .padding(16)
        .background(Theme.background)
        .dynamicTypeSize(.accessibility5)
        .fontWidth(.condensed)
}
