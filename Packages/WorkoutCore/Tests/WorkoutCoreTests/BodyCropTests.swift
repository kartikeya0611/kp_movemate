import CoreGraphics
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
    ])
    func cropsAndSides(parts: [BodyPart], side: BodySide, crop: BodyCrop) {
        #expect(BodyCrop.side(for: Set(parts)) == side)
        #expect(BodyCrop.best(for: Set(parts)) == crop)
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
