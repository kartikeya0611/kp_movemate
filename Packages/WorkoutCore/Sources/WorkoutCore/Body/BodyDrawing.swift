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
