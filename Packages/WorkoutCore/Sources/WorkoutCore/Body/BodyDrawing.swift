import CoreGraphics
import Foundation

/// The body from the front and from the back (`data/body-drawing.json`, made by
/// `scripts/make-body-drawing.py`). Reading it cuts the split muscles, so make one and keep it.
public struct BodyDrawing: Sendable {
    public struct Shape: Sendable {
        /// Nil: drawn, never lit.
        public let part: BodyPart?
        public var path: CGPath { fixed.path }

        private let fixed: FixedPath

        init(part: BodyPart?, path: CGPath) {
            self.part = part
            fixed = FixedPath(path: path)
        }
    }

    public enum Failure: Error, Equatable {
        case splitWithoutBothParts
    }

    /// The space all the shapes are in.
    public static let size = CGSize(width: 1024, height: 1536)

    private let front: Picture
    private let back: Picture

    public init(data: Data) throws {
        let file = try JSONDecoder().decode(DrawingFile.self, from: data)
        front = try Picture(file.front)
        back = try Picture(file.back)
    }

    public func outline(_ side: BodySide) -> CGPath {
        picture(side).outline.path
    }

    public func shapes(_ side: BodySide) -> [Shape] {
        picture(side).shapes
    }

    /// The shapes of `parts` that are drawn on `side`.
    public func paths(of parts: Set<BodyPart>, on side: BodySide) -> [CGPath] {
        shapes(side).filter { $0.part.map(parts.contains) ?? false }.map(\.path)
    }

    /// One line around `parts` on `side`, with none across them. A muscle is often drawn as several shapes that nearly
    /// touch; those are joined first. Takes a few milliseconds, so keep the result.
    public func contour(of parts: Set<BodyPart>, on side: BodySide) -> CGPath {
        // The widest gap that is closed. The abs, quads and triceps have wide ones between their pieces. The rest of the
        // back has not, and there that much would tie the hamstrings and calves together in ragged bridges.
        let hasWideGaps = side == .front || !parts.isDisjoint(with: [.tricepsLong, .tricepsRest])
        let gap: CGFloat = hasWideGaps ? 9 : 3
        func edge(of path: CGPath) -> CGPath {
            path.copy(strokingWithWidth: gap, lineCap: .round, lineJoin: .round, miterLimit: 1)
        }

        // Grown by half the gap, so that the shapes meet, then shrunk by as much.
        let grown = paths(of: parts, on: side).reduce(CGMutablePath() as CGPath) { $0.union($1).union(edge(of: $1)) }
        let filled = CGMutablePath()
        for piece in grown.componentsSeparated() {
            // The largest line of a piece goes around it; the others are holes.
            let outer = piece.closedLines.max {
                $0.boundingBoxOfPath.width * $0.boundingBoxOfPath.height
                    < $1.boundingBoxOfPath.width * $1.boundingBoxOfPath.height
            }
            if let outer { filled.addPath(outer) }
        }
        // Path arithmetic leaves specks far smaller than a pixel, which would still be drawn as dots.
        let contour = CGMutablePath()
        for line in filled.subtracting(edge(of: filled)).closedLines
        where max(line.boundingBoxOfPath.width, line.boundingBoxOfPath.height) > 1 {
            contour.addPath(line)
        }
        return contour
    }

    private func picture(_ side: BodySide) -> Picture {
        switch side {
        case .front: front
        case .back: back
        }
    }

    private struct Picture: Sendable {
        let outline: FixedPath
        let shapes: [Shape]

        init(_ file: DrawingFile.Picture) throws {
            outline = FixedPath(path: try PathReader.path(file.outline))
            shapes = try file.shapes.flatMap { shape -> [Shape] in
                let path = try PathReader.path(shape.d)
                guard let cut = shape.cut else { return [Shape(part: shape.part, path: path)] }
                guard let inside = shape.inside, let outside = shape.outside else {
                    throw Failure.splitWithoutBothParts
                }
                let line = try PathReader.path(cut)
                return [
                    Shape(part: inside, path: path.intersection(line)),
                    Shape(part: outside, path: path.subtracting(line)),
                ]
            }
        }
    }

    /// Unchecked: `CGPath` isn't marked Sendable, but these are never changed after they are made.
    private struct FixedPath: @unchecked Sendable {
        let path: CGPath
    }

    private struct DrawingFile: Decodable {
        /// A whole shape has `part`; a split one has `cut`, `inside` and `outside`.
        struct Shape: Decodable {
            let d: String
            let part: BodyPart?
            let cut: String?
            let inside: BodyPart?
            let outside: BodyPart?
        }

        struct Picture: Decodable {
            let outline: String
            let shapes: [Shape]
        }

        let front: Picture
        let back: Picture
    }
}

extension CGPath {
    /// The path cut where it starts anew.
    public var closedLines: [CGPath] {
        var lines: [CGMutablePath] = []
        applyWithBlock { element in
            let points = element.pointee.points
            if element.pointee.type == .moveToPoint { lines.append(CGMutablePath()) }
            guard let line = lines.last else { return }
            switch element.pointee.type {
            case .moveToPoint: line.move(to: points[0])
            case .addLineToPoint: line.addLine(to: points[0])
            case .addQuadCurveToPoint: line.addQuadCurve(to: points[1], control: points[0])
            case .addCurveToPoint: line.addCurve(to: points[2], control1: points[0], control2: points[1])
            case .closeSubpath: line.closeSubpath()
            @unknown default: break
            }
        }
        return lines
    }
}
