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
                        for muscle in figure.trained {
                            muscle.draw(level: level(muscle.index, at: timeline.date, schedule), in: context)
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
        let outline: Path
        let muscles: Path
        let trained: [RisingMuscle]
    }

    private func makeFigures() {
        guard figures.isEmpty, let drawing = BodyLibrary.drawing else { return }
        figures = summary.sides.map { side in
            Figure(
                outline: Path(drawing.outline(side)),
                muscles: Path(joining: drawing.shapes(side).map(\.path)),
                trained: summary.muscles.enumerated().compactMap { index, muscle in
                    RisingMuscle(index: index, parts: summary.parts[muscle] ?? [], on: side, of: drawing)
                })
        }
    }
}
