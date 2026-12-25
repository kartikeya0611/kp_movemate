import SwiftUI

/// The outline of the whole Watch screen, moved inwards by `inset`. It starts at the top centre and runs clockwise.
///
/// SwiftUI's own shape for this, `ConcentricRectangle`, isn't used: Apple documents neither where its outline starts,
/// which a shrinking line depends on, nor that a Watch app's screen passes it the corner size.
struct ScreenEdge: Shape {
    let inset: CGFloat

    func path(in rect: CGRect) -> Path {
        let edge = rect.insetBy(dx: inset, dy: inset)
        let radius = Self.cornerRadius(screenWidth: rect.width) - inset
        let topRight = CGPoint(x: edge.maxX, y: edge.minY)
        let bottomRight = CGPoint(x: edge.maxX, y: edge.maxY)
        let bottomLeft = CGPoint(x: edge.minX, y: edge.maxY)
        let topLeft = CGPoint(x: edge.minX, y: edge.minY)
        let topCentre = CGPoint(x: edge.midX, y: edge.minY)

        var path = Path()
        path.move(to: topCentre)
        // Each arc also draws the straight line that leads to it.
        path.addArc(tangent1End: topRight, tangent2End: bottomRight, radius: radius)
        path.addArc(tangent1End: bottomRight, tangent2End: bottomLeft, radius: radius)
        path.addArc(tangent1End: bottomLeft, tangent2End: topLeft, radius: radius)
        path.addArc(tangent1End: topLeft, tangent2End: topRight, radius: radius)
        path.addLine(to: topCentre)
        return path
    }

    /// For the Apple Watch SE 3 only, from Xcode's device files: 162 points wide (40 mm) and 184 points (44 mm).
    /// Another model needs its own number here: a rounder screen would cut off part of the line at the corners.
    private static func cornerRadius(screenWidth: CGFloat) -> CGFloat {
        screenWidth < 173 ? 28 : 34
    }
}
