import SwiftUI
import WorkoutCore

/// Trained parts of one muscle on one side of the body, which fill with their colour from bottom to top.
struct RisingMuscle {
    /// Its place in the order of filling.
    let index: Int
    private let colour: Color
    private let path: Path
    private let bounds: CGRect

    /// Nil when none of `parts` is drawn on `side`.
    init?(
        index: Int, parts: Set<BodyPart>, colour: Color = Theme.accent, on side: BodySide, of drawing: BodyDrawing
    ) {
        let path = Path(joining: drawing.paths(of: parts, on: side))
        guard !path.isEmpty else { return nil }
        self.index = index
        self.colour = colour
        self.path = path
        bounds = path.boundingRect
    }

    /// `level` goes from 0 to 1. `context` is in the drawing's space.
    func draw(level: Double, in context: GraphicsContext) {
        guard level > 0 else { return }
        guard level < 1 else {
            context.fill(path, with: .color(colour))
            return
        }
        var context = context
        let height = bounds.height * level
        context.clip(to: Path(CGRect(x: bounds.minX, y: bounds.maxY - height, width: bounds.width, height: height)))
        // Pale while it rises, its own colour once it is full.
        context.fill(path, with: .color(Theme.pale.mix(with: colour, by: max(0, level * 2 - 1))))
    }
}

extension Path {
    init(joining pieces: [CGPath]) {
        self.init()
        for piece in pieces {
            addPath(Path(piece))
        }
    }
}
