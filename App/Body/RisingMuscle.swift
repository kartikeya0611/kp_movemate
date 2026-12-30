import SwiftUI
import WorkoutCore

/// One muscle's trained parts on one side of the body, which fill with orange from bottom to top.
struct RisingMuscle {
    /// Its place in the order of filling.
    let index: Int
    private let path: Path
    private let bounds: CGRect

    /// Nil when none of `parts` is drawn on `side`.
    init?(index: Int, parts: Set<BodyPart>, on side: BodySide, of drawing: BodyDrawing) {
        let path = Path(joining: drawing.paths(of: parts, on: side))
        guard !path.isEmpty else { return nil }
        self.index = index
        self.path = path
        bounds = path.boundingRect
    }

    /// `level` goes from 0 to 1. `context` is in the drawing's space.
    func draw(level: Double, in context: GraphicsContext) {
        guard level > 0 else { return }
        guard level < 1 else {
            context.fill(path, with: .color(Theme.accent))
            return
        }
        var context = context
        let height = bounds.height * level
        context.clip(to: Path(CGRect(x: bounds.minX, y: bounds.maxY - height, width: bounds.width, height: height)))
        // Pale while it rises, orange once it is full.
        context.fill(path, with: .color(Self.rising.mix(with: Theme.accent, by: max(0, level * 2 - 1))))
    }

    private static let rising = Color(red: 0xFF / 255, green: 0xD6 / 255, blue: 0xC4 / 255)
}

extension Path {
    init(joining pieces: [CGPath]) {
        self.init()
        for piece in pieces {
            addPath(Path(piece))
        }
    }
}
