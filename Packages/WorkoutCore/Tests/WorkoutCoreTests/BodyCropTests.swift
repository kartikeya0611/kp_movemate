import CoreGraphics
import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

struct BodyCropTests {
    @Test(arguments: [
        ([BodyPart.outerQuad, .innerQuad, .mainGlutes, .upperGlutes], BodySide.front, BodyCrop.legs),
        ([.rearShoulder, .upperBack], .back, .torso),
        ([.upperCalf], .back, .legs),
        ([.lowerAbs], .front, .core),
        ([.upperAbs, .sideAbs], .front, .core),
        ([.lowerAbs, .upperChest], .front, .torso),
        ([.upperChest, .hamstrings], .front, .whole),
        ([], .front, .whole),
        // Two muscles against one, though the biceps are cut in two.
        ([.lats, .upperBack, .bicepsLong, .bicepsShort], .back, .torso),
        ([.lats, .upperForearm], .back, .torso),
        ([.upperForearm], .front, .torso),
    ])
    func cropsAndSides(parts: [BodyPart], side: BodySide, crop: BodyCrop) {
        #expect(BodyCrop.side(for: Set(parts)) == side)
        #expect(BodyCrop.best(for: Set(parts)) == crop)
    }

    /// The small bodies on the day cards.
    @Test @MainActor func sidesOfTheSeedPlansDays() throws {
        let ctx = try makeContext()
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        let targets = try MuscleTargets(data: exerciseMusclesData())
        let days = try ctx.fetch(FetchDescriptor<PlanDay>())
        func side(_ name: String) throws -> BodySide {
            BodyCrop.side(for: TrainedParts.parts(of: try #require(days.first { $0.name == name }), targets: targets))
        }

        #expect(try side("Pull") == .back)
        #expect(try side("Push") == .front)
        #expect(try side("Legs") == .back)
        #expect(try side("Upper") == .front)
        #expect(try side("Delts + Arms") == .front)
    }

    /// Counting muscles instead of parts changes nothing for an exercise on its own.
    @Test func sidesOfTheListedExercises() throws {
        struct List: Decodable {
            struct Row: Decodable {
                let exercise: String
                let parts: Set<BodyPart>
            }
            let exercises: [Row]
        }
        let list = try JSONDecoder().decode(List.self, from: exerciseMusclesData())

        #expect(list.exercises.count == 37)
        for row in list.exercises {
            let back = row.parts.filter { $0.mainSide == .back }.count
            let byParts: BodySide = back > row.parts.count - back ? .back : .front
            #expect(BodyCrop.side(for: row.parts) == byParts, "\(row.exercise)")
        }
    }

    @Test func rectangles() {
        #expect(BodyCrop.whole.rect == CGRect(origin: .zero, size: BodyDrawing.size))
        #expect(BodyCrop.torso.rect == CGRect(x: 200, y: 190, width: 624, height: 570))
        #expect(BodyCrop.core.rect == CGRect(x: 260, y: 300, width: 504, height: 460))
        #expect(BodyCrop.legs.rect == CGRect(x: 290, y: 620, width: 444, height: 740))
    }

    /// A small drawing must not cut off what it lights.
    @Test func everyPartFitsItsOwnCrop() throws {
        let drawing = try BodyDrawing(data: bodyDrawingData())

        for part in BodyPart.allCases {
            // 2 units of 1536 to spare: the lower calf ends a unit below the legs area.
            let crop = BodyCrop.best(for: [part]).rect.insetBy(dx: -2, dy: -2)
            for shape in drawing.shapes(part.mainSide) where shape.part == part {
                #expect(crop.contains(shape.path.boundingBoxOfPath), "\(part): \(shape.path.boundingBoxOfPath)")
            }
        }
    }
}
