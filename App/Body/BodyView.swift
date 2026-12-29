import SwiftUI
import WorkoutCore

/// A large body. Lit muscles and outlined parts are views of their own, so a change to them can be animated.
/// VoiceOver finds nothing in it: the screen says what it shows. For small bodies use `BodyThumbnail`.
struct BodyView: View {
    let side: BodySide
    var lit: Set<BodyPart> = []
    var outlined: Set<BodyPart> = []
    var palette = BodyPalette.onBackground

    var body: some View {
        ZStack {
            if let drawing = BodyLibrary.drawing {
                let shapes = drawing.shapes(side)
                BodyShape(paths: [drawing.outline(side)])
                    .fill(palette.figure)
                BodyShape(paths: shapes.map(\.path))
                    .fill(palette.muscles)
                ForEach(litByMuscle, id: \.self) { parts in
                    BodyShape(paths: shapes.filter { $0.part.map(parts.contains) ?? false }.map(\.path))
                        .fill(Theme.accent)
                }
                // Last, so a part that is both shows both.
                ForEach(BodyPart.allCases.filter(outlined.contains), id: \.self) { part in
                    BodyShape(paths: shapes.filter { $0.part == part }.map(\.path))
                        .stroke(Theme.bright, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                }
            }
        }
        .aspectRatio(BodyDrawing.size, contentMode: .fit)
    }

    /// The lit parts of a muscle together: filled one by one, the halves of a split muscle would show a line between them.
    private var litByMuscle: [[BodyPart]] {
        Muscle.allCases.map { $0.parts.filter(lit.contains) }.filter { !$0.isEmpty }
    }
}

/// Pieces of the body drawing, scaled from the drawing's space to the view's.
private struct BodyShape: Shape {
    private let pieces: Path

    init(paths: [CGPath]) {
        var pieces = Path()
        for path in paths {
            pieces.addPath(Path(path))
        }
        self.pieces = pieces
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
