import SwiftUI
import WorkoutCore

/// The Plan animation after a workout: what it added to the week fills, then a white line draws itself around what the
/// next day trains.
struct BodyMotion: Equatable {
    let filling: Set<BodyPart>
    let outlined: Set<BodyPart>
    let start: Date

    /// Both figures keep the same times, whichever of the muscles they show.
    var muscles: [Muscle] {
        Muscle.allCases.filter { !filling.isDisjoint(with: $0.parts) }
    }

    var schedule: FillSchedule { FillSchedule(count: muscles.count, gap: 0.35) }

    /// In seconds.
    var length: Double { schedule.end + (outlined.isEmpty ? 0 : Self.drawing) }

    /// How much of the line is there, from 0 to 1, starting and ending slowly.
    func drawn(at time: Double) -> Double {
        let x = min(max((time - schedule.end) / Self.drawing, 0), 1)
        return x * x * (3 - 2 * x)
    }

    private static let drawing = 1.8
}

/// The moving part of one side, over a `BodyView` without it. Draws every frame, so it is there only while it moves.
struct BodyMotionView: View {
    let side: BodySide
    let motion: BodyMotion

    /// Made once: only how much of them is drawn changes from frame to frame.
    @State private var muscles: [RisingMuscle] = []
    @State private var lines: [Path] = []

    var body: some View {
        let schedule = motion.schedule
        // Read here, not in the drawing code: see `FinishBody`.
        let muscles = muscles
        let lines = lines
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSince(motion.start)
                let zoom = size.width / BodyDrawing.size.width
                context.scaleBy(x: zoom, y: zoom)
                for muscle in muscles {
                    muscle.draw(level: schedule.level(muscle.index, at: time), in: context)
                }
                let drawn = motion.drawn(at: time)
                guard drawn > 0 else { return }
                for line in lines {
                    context.stroke(
                        drawn < 1 ? line.trimmedPath(from: 0, to: drawn) : line, with: .color(Theme.bright),
                        style: BodyView.lineStyle(zoom: zoom))
                }
            }
        }
        // The next day can change meanwhile, by a plan from Muse.
        .onChange(of: motion, initial: true, makeShapes)
    }

    private func makeShapes() {
        guard let drawing = BodyLibrary.drawing else { return }
        muscles = motion.muscles.enumerated().compactMap { index, muscle in
            RisingMuscle(index: index, parts: motion.filling.intersection(muscle.parts), on: side, of: drawing)
        }
        // Each closed line by itself, so left and right are drawn at the same time.
        lines = Muscle.allCases
            .map { motion.outlined.intersection($0.parts) }
            .filter { !$0.isEmpty }
            .compactMap { BodyLibrary.contour(of: $0, on: side) }
            .flatMap(\.closedLines)
            .map { Path($0) }
    }
}
