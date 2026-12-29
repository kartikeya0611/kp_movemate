import CoreGraphics
import Foundation
import Testing
@testable import WorkoutCore

struct BodyDrawingTests {
    /// The line both halves of the body are mirrored on.
    private let middle: CGFloat = 511.75

    private let drawing: BodyDrawing

    init() throws {
        drawing = try BodyDrawing(data: bodyDrawingData())
    }

    private func paths(_ part: BodyPart, _ side: BodySide) -> [CGPath] {
        drawing.shapes(side).filter { $0.part == part }.map(\.path)
    }

    private func bounds(_ paths: [CGPath]) -> CGRect {
        paths.reduce(.null) { $0.union($1.boundingBoxOfPath) }
    }

    /// The pieces on one half of the picture.
    private func half(_ part: BodyPart, _ side: BodySide, left: Bool) -> [CGPath] {
        paths(part, side).filter { ($0.boundingBoxOfPath.midX < middle) == left }
    }

    private func area(_ path: CGPath) -> CGFloat {
        var total: CGFloat = 0
        var start = CGPoint.zero
        var last = CGPoint.zero
        func add(_ point: CGPoint) {
            total += (last.x * point.y - point.x * last.y) / 2
            last = point
        }
        path.flattened(threshold: 0.1).applyWithBlock { element in
            switch element.pointee.type {
            case .moveToPoint:
                start = element.pointee.points[0]
                last = start
            case .addLineToPoint: add(element.pointee.points[0])
            case .closeSubpath: add(start)
            default: break
            }
        }
        return abs(total)
    }

    @Test func everyPartIsDrawn() {
        for part in BodyPart.allCases {
            let drawn = paths(part, part.mainSide)
            #expect(!drawn.isEmpty, "\(part) has no shape")
            #expect(drawn.allSatisfy { area($0) > 10 }, "\(part) has an empty shape")
        }
    }

    /// The design's part table, counted: a piece more or less would light the wrong place.
    @Test func eachPartHasThePiecesOfTheTable() {
        let front: [BodyPart: Int] = [
            .upperChest: 2, .lowerChest: 2, .frontShoulder: 2, .sideShoulder: 2, .bicepsLong: 2, .bicepsShort: 2,
            .upperForearm: 2, .upperTraps: 2, .upperAbs: 4, .lowerAbs: 4, .sideAbs: 8, .outerQuad: 2, .innerQuad: 2,
            .middleQuad: 2, .innerThighs: 2, .upperCalf: 2,
        ]
        let back: [BodyPart: Int] = [
            .sideShoulder: 2, .rearShoulder: 2, .tricepsLong: 2, .tricepsRest: 4, .lats: 4, .upperBack: 6,
            .upperTraps: 2, .lowerBack: 2, .sideAbs: 4, .hamstrings: 6, .mainGlutes: 2, .upperGlutes: 2,
            .sideGlutes: 2, .innerThighs: 2, .upperCalf: 4, .lowerCalf: 2,
        ]
        for part in BodyPart.allCases {
            #expect(paths(part, .front).count == front[part, default: 0], "\(part), front")
            #expect(paths(part, .back).count == back[part, default: 0], "\(part), back")
        }
        #expect(drawing.shapes(.front).count == 62)
        #expect(drawing.shapes(.back).count == 72)
    }

    @Test func partsAreOnBothHalves() {
        for part in BodyPart.allCases {
            let box = bounds(paths(part, part.mainSide))
            #expect(box.minX < middle && box.maxX > middle, "\(part) is on one half only")
        }
    }

    @Test func upperChestIsAboveLowerChest() {
        #expect(bounds(paths(.upperChest, .front)).midY < bounds(paths(.lowerChest, .front)).midY)
        for upper in paths(.upperChest, .front) {
            for lower in paths(.lowerChest, .front) {
                #expect(area(upper.intersection(lower)) < 1)
            }
        }
        // The right half is cut along the mirrored line, so both halves come out alike.
        for part in [BodyPart.upperChest, .lowerChest] {
            let left = half(part, .front, left: true).map(area).reduce(0, +)
            let right = half(part, .front, left: false).map(area).reduce(0, +)
            #expect(left > 1000)
            #expect(abs(left - right) < left * 0.1, "\(part)")
        }
    }

    @Test func longHeadIsTheOuterHalfOfTheBiceps() {
        let leftLong = bounds(half(.bicepsLong, .front, left: true))
        let leftShort = bounds(half(.bicepsShort, .front, left: true))
        let rightLong = bounds(half(.bicepsLong, .front, left: false))
        let rightShort = bounds(half(.bicepsShort, .front, left: false))

        #expect(leftLong.midX < leftShort.midX)
        #expect(rightLong.midX > rightShort.midX)
        for long in paths(.bicepsLong, .front) {
            for short in paths(.bicepsShort, .front) {
                #expect(area(long.intersection(short)) < 1)
            }
        }
    }

    /// How far a part's pieces on one half are from the middle, and how high they are.
    private func place(_ part: BodyPart, _ side: BodySide, left: Bool) throws -> (out: CGFloat, midY: CGFloat, top: CGFloat) {
        let pieces = half(part, side, left: left)
        try #require(!pieces.isEmpty, "\(part) has no piece on this half")
        let box = bounds(pieces)
        return (abs(box.midX - middle), box.midY, box.minY)
    }

    // The counts can't see two parts with as many pieces swapped, so their places are checked too.

    @Test(arguments: [true, false])
    func frontPartsAreInPlace(left: Bool) throws {
        func at(_ part: BodyPart) throws -> (out: CGFloat, midY: CGFloat, top: CGFloat) {
            try place(part, .front, left: left)
        }

        #expect(try at(.upperAbs).midY < at(.lowerAbs).midY)
        #expect(try at(.outerQuad).out > at(.middleQuad).out)
        #expect(try at(.middleQuad).out > at(.innerQuad).out)
        #expect(try at(.frontShoulder).out < at(.sideShoulder).out)

        // The rest of the forearm and the hand are never lit, so they are found by where they are.
        let forearm = drawing.shapes(.front).filter { shape in
            let box = shape.path.boundingBoxOfPath
            return shape.part == nil && (box.midX < middle) == left && abs(box.midX - middle) > 180
                && box.midY > 520 && box.midY < 750
        }.map(\.path)
        try #require(!forearm.isEmpty)
        #expect(try at(.upperForearm).out > abs(bounds(forearm).midX - middle))
    }

    @Test(arguments: [true, false])
    func backPartsAreInPlace(left: Bool) throws {
        func at(_ part: BodyPart) throws -> (out: CGFloat, midY: CGFloat, top: CGFloat) {
            try place(part, .back, left: left)
        }

        #expect(try at(.upperGlutes).top < at(.mainGlutes).top)
        #expect(try at(.sideGlutes).top < at(.upperGlutes).top)
        #expect(try at(.rearShoulder).out < at(.sideShoulder).out)
        #expect(try at(.upperCalf).midY < at(.lowerCalf).midY)
        #expect(try at(.tricepsLong).out < at(.tricepsRest).out)
        #expect(try at(.upperTraps).midY < at(.upperBack).midY)
        #expect(try at(.upperBack).midY < at(.lats).midY)
        #expect(try at(.lats).midY < at(.lowerBack).midY)
        #expect(try at(.innerThighs).out < at(.hamstrings).out)
    }

    @Test(arguments: [#""outside":"lowerChest""#, #""inside":"upperChest""#])
    func splitShapeNeedsBothParts(only: String) {
        let picture = #"{"outline":"M0 0L1 1Z","shapes":[{"cut":"M0 0L1 0L1 1Z","d":"M0 0L2 0L2 2Z",\#(only)}]}"#
        let json = #"{"version":1,"front":\#(picture),"back":\#(picture)}"#

        #expect(throws: BodyDrawing.Failure.self) { try BodyDrawing(data: Data(json.utf8)) }
    }

    /// Front 19.1, 20.2, 24.0, 24.1, 24.3, 24.4, 25.0, 25.1 and 25.2 in the source file, found by where they are.
    @Test(arguments: [
        CGRect(x: 426, y: 693, width: 41, height: 199),
        CGRect(x: 554, y: 694, width: 40, height: 191),
        CGRect(x: 354, y: 1163, width: 24, height: 128),
        CGRect(x: 401, y: 1165, width: 12, height: 121),
        CGRect(x: 641, y: 1177, width: 22, height: 115),
        CGRect(x: 364, y: 1038, width: 39, height: 256),
        CGRect(x: 347, y: 1024, width: 26, height: 154),
        CGRect(x: 648, y: 1030, width: 25, height: 142),
        CGRect(x: 616, y: 1044, width: 40, height: 252),
    ])
    func kneecapsAndShinsBelongToNoPart(box: CGRect) {
        let found = drawing.shapes(.front).filter { shape in
            let bounds = shape.path.boundingBoxOfPath
            return abs(bounds.minX - box.minX) < 3 && abs(bounds.maxX - box.maxX) < 3
                && abs(bounds.minY - box.minY) < 3 && abs(bounds.maxY - box.maxY) < 3
        }

        #expect(found.count == 1)
        #expect(found.first?.part == nil)
    }

    /// A line across the muscle would be one closed line more.
    @Test(arguments: [
        ([BodyPart.lats], BodySide.back, 2),
        ([.upperBack], .back, 2),
        ([.tricepsLong, .tricepsRest], .back, 2),
        ([.mainGlutes, .upperGlutes], .back, 2),
        ([.outerQuad, .innerQuad], .front, 4),
        ([.upperAbs, .lowerAbs], .front, 1),
        ([.lats], .front, 0),
        ([], .back, 0),
    ])
    func contourGoesAroundTheMuscle(parts: [BodyPart], side: BodySide, lines: Int) {
        let parts = Set(parts)
        let contour = drawing.contour(of: parts, on: side)
        #expect(contour.closedLines.count == lines)

        let muscle = bounds(drawing.paths(of: parts, on: side))
        guard !muscle.isNull else { return }
        let around = contour.boundingBoxOfPath
        #expect(muscle.insetBy(dx: -2, dy: -2).contains(around), "It must not reach beyond the muscle")
        #expect(around.insetBy(dx: -2, dy: -2).contains(muscle), "It must not leave any of the muscle out")
    }

    @Test func shapesStayInsideTheDrawing() {
        let frame = CGRect(origin: .zero, size: BodyDrawing.size)
        for side in BodySide.allCases {
            #expect(!drawing.outline(side).isEmpty)
            #expect(frame.contains(drawing.outline(side).boundingBoxOfPath))
            #expect(drawing.shapes(side).allSatisfy { frame.contains($0.path.boundingBoxOfPath) })
        }
    }

    @Test func readerHandlesRepeatedCurvesAndRejectsOthers() throws {
        let path = try PathReader.path("M0 0C1 1 2 2 3 3 4 4 5 5 6 6Z")

        #expect(path.currentPoint == .zero)
        #expect(path.boundingBoxOfPath == CGRect(x: 0, y: 0, width: 6, height: 6))
        #expect(throws: PathReader.Failure.self) { try PathReader.path("M0 0Q1 1 2 2") }
        #expect(throws: PathReader.Failure.self) { try PathReader.path("M0 0m1 1") }
        #expect(throws: PathReader.Failure.self) { try PathReader.path("M0 0L1") }
        #expect(throws: PathReader.Failure.self) { try PathReader.path("L1 1") }
    }
}
