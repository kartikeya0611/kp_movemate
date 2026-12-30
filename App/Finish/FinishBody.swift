import SwiftUI
import WorkoutCore

/// The body on the finish screen, from the sides that were trained. Its muscles fill from bottom to top, one after the
/// other. Hidden from VoiceOver, because the muscles are written below it.
struct FinishBody: View {
    enum Filling: Equatable {
        case empty
        case since(Date)
        case full
    }

    let summary: FinishSummary
    let filling: Filling

    /// Made once, when the view appears: only the levels change from frame to frame.
    @State private var figures: [Figure] = []

    var body: some View {
        let schedule = FillSchedule(count: summary.muscles.count)
        // Read here, not in the drawing code: a canvas doesn't notice a state that is only read inside, and stays empty.
        let figures = figures
        ZStack {
            // Doesn't depend on the time, so it is drawn once.
            Canvas { context, size in
                for (index, figure) in figures.enumerated() {
                    let context = Self.context(context, for: index, in: size)
                    context.fill(figure.outline, with: .color(BodyPalette.onBackground.figure))
                    context.fill(figure.muscles, with: .color(BodyPalette.onBackground.muscles))
                }
            }
            TimelineView(.animation(paused: !isMoving)) { timeline in
                Canvas { context, size in
                    for (index, figure) in figures.enumerated() {
                        let context = Self.context(context, for: index, in: size)
                        for fill in figure.fills {
                            Self.draw(fill, level: level(fill.index, at: timeline.date, schedule), in: context)
                        }
                    }
                }
            }
        }
        .aspectRatio(aspectRatio, contentMode: .fit)
        .accessibilityHidden(true)
        .onAppear(perform: makeFigures)
    }

    private var isMoving: Bool {
        if case .since = filling { true } else { false }
    }

    private func level(_ index: Int, at date: Date, _ schedule: FillSchedule) -> Double {
        switch filling {
        case .empty: 0
        case .since(let start): schedule.level(index, at: date.timeIntervalSince(start))
        case .full: 1
        }
    }

    private static func draw(_ fill: Figure.Fill, level: Double, in context: GraphicsContext) {
        guard level > 0 else { return }
        guard level < 1 else {
            context.fill(fill.path, with: .color(Theme.accent))
            return
        }
        var context = context
        let height = fill.bounds.height * level
        context.clip(to: Path(CGRect(
            x: fill.bounds.minX, y: fill.bounds.maxY - height, width: fill.bounds.width, height: height)))
        // Pale while it rises, orange once it is full.
        context.fill(fill.path, with: .color(Self.rising.mix(with: Theme.accent, by: max(0, level * 2 - 1))))
    }

    private static let rising = Color(red: 0xFF / 255, green: 0xD6 / 255, blue: 0xC4 / 255)

    // MARK: - Layout

    /// Where the figure stands in the drawing, which has wide margins.
    private static let area = CGRect(x: 170, y: 58, width: 684, height: 1390)
    /// Between two figures, in the drawing's space.
    private static let gap: CGFloat = 70

    private var aspectRatio: CGFloat {
        let count = CGFloat(max(summary.sides.count, 1))
        return (Self.area.width * count + Self.gap * (count - 1)) / Self.area.height
    }

    /// Draws in the drawing's space, with the figure at `index` in its place.
    private static func context(_ context: GraphicsContext, for index: Int, in size: CGSize) -> GraphicsContext {
        var context = context
        let zoom = size.height / area.height
        context.scaleBy(x: zoom, y: zoom)
        context.translateBy(x: CGFloat(index) * (area.width + gap) - area.minX, y: -area.minY)
        return context
    }

    // MARK: - Shapes

    private struct Figure {
        /// One muscle's trained parts together.
        struct Fill {
            /// Its place in the order of filling.
            let index: Int
            let path: Path
            let bounds: CGRect
        }

        let outline: Path
        let muscles: Path
        let fills: [Fill]
    }

    private func makeFigures() {
        guard figures.isEmpty, let drawing = BodyLibrary.drawing else { return }
        figures = summary.sides.map { side in
            Figure(
                outline: Path(drawing.outline(side)),
                muscles: Self.joined(drawing.shapes(side).map(\.path)),
                fills: summary.muscles.enumerated().compactMap { index, muscle in
                    let path = Self.joined(drawing.paths(of: summary.parts[muscle] ?? [], on: side))
                    return path.isEmpty ? nil : Figure.Fill(index: index, path: path, bounds: path.boundingRect)
                })
        }
    }

    private static func joined(_ paths: [CGPath]) -> Path {
        var joined = Path()
        for path in paths {
            joined.addPath(Path(path))
        }
        return joined
    }
}
