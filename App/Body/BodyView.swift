import SwiftUI
import WorkoutCore

/// A large body. Lit and outlined muscles are views of their own, so a change to them can be animated.
/// VoiceOver finds nothing in it: the screen says what it shows. For small bodies use `BodyThumbnail`.
struct BodyView: View {
    let side: BodySide
    var lit: Set<BodyPart> = []
    var outlined: Set<BodyPart> = []
    /// Further lit parts, each in a colour of its own.
    var colours: [BodyPart: Color] = [:]
    /// What moves at the moment, besides what is lit and outlined.
    var motion: BodyMotion?
    var palette = BodyPalette.onBackground

    var body: some View {
        ZStack {
            if let drawing = BodyLibrary.drawing {
                BodyShape(paths: [drawing.outline(side)])
                    .fill(palette.figure)
                BodyShape(paths: drawing.shapes(side).map(\.path))
                    .fill(palette.muscles)
                // A muscle's lit parts together: filled one by one, the halves of a split muscle would show a line
                // between them. Known by the muscle, so its view stays the same one when its parts change.
                ForEach(muscles(in: lit), id: \.self) { muscle in
                    BodyShape(paths: drawing.paths(of: lit.intersection(muscle.parts), on: side))
                        .fill(Theme.accent)
                }
                // As above, a muscle's parts of one colour together.
                ForEach(muscles(in: Set(colours.keys)), id: \.self) { muscle in
                    ForEach(colours(of: muscle), id: \.self) { colour in
                        BodyShape(paths: drawing.paths(of: Set(muscle.parts.filter { colours[$0] == colour }), on: side))
                            .fill(colour)
                    }
                }
                // Last, so a part that is both shows both.
                ForEach(muscles(in: outlined), id: \.self) { muscle in
                    if let contour = BodyLibrary.contour(of: outlined.intersection(muscle.parts), on: side) {
                        BodyShape(paths: [contour])
                            .stroke(Theme.bright, style: Self.lineStyle())
                    }
                }
                if let motion {
                    BodyMotionView(side: side, motion: motion)
                }
            }
        }
        .aspectRatio(BodyDrawing.size, contentMode: .fit)
    }

    /// The line around a muscle. `zoom` is that of the space it is drawn in.
    static func lineStyle(zoom: CGFloat = 1) -> StrokeStyle {
        StrokeStyle(lineWidth: 1.25 / zoom, lineJoin: .round)
    }

    private func muscles(in parts: Set<BodyPart>) -> [Muscle] {
        Muscle.allCases.filter { !parts.isDisjoint(with: $0.parts) }
    }

    /// The colours of a muscle's parts, each once.
    private func colours(of muscle: Muscle) -> [Color] {
        muscle.parts.reduce(into: []) { found, part in
            if let colour = colours[part], !found.contains(colour) { found.append(colour) }
        }
    }
}

/// Pieces of the body drawing, scaled from the drawing's space to the view's.
private struct BodyShape: Shape {
    private let pieces: Path

    init(paths: [CGPath]) {
        pieces = Path(joining: paths)
    }

    func path(in rect: CGRect) -> Path {
        pieces.applying(
            CGAffineTransform(translationX: rect.minX, y: rect.minY)
                .scaledBy(x: rect.width / BodyDrawing.size.width, y: rect.height / BodyDrawing.size.height)
        )
    }
}

#Preview("Lit, outlined and both") {
    // Upper chest, lats and main glutes are both.
    let lit: Set<BodyPart> = [.upperChest, .lowerChest, .sideShoulder, .bicepsLong, .lats, .upperBack, .mainGlutes]
    let outlined: Set<BodyPart> = [.upperChest, .outerQuad, .innerQuad, .lats, .mainGlutes, .upperGlutes, .hamstrings, .lowerCalf]
    VStack(spacing: 24) {
        HStack {
            BodyView(side: .front, lit: lit, outlined: outlined)
            BodyView(side: .back, lit: lit, outlined: outlined)
        }
        HStack {
            BodyView(side: .front, lit: lit, outlined: outlined, palette: .onCard)
            BodyView(side: .back, lit: lit, outlined: outlined, palette: .onCard)
        }
        .background(Theme.surface)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Theme.background)
}
