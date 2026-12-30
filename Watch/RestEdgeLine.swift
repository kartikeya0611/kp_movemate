import SwiftUI

/// The line round the screen's edge that shrinks back to the top centre as the rest runs.
struct RestEdgeLine: View {
    /// How much of the line is left, from 1 down to 0.
    let fractionLeft: Double
    /// White instead of orange, for the last seconds.
    let isEnding: Bool

    /// True on the dimmed screen shown while the wrist is down.
    @Environment(\.isLuminanceReduced) private var isDimmed

    private static let width: CGFloat = 6

    var body: some View {
        ZStack {
            if !isDimmed {
                line(width: Self.width, upTo: 1)
                    .foregroundStyle(Color(white: 0.16))
                // The glow is two wider, see-through lines: far cheaper to draw than a blur.
                line(width: 14, upTo: fractionLeft)
                    .foregroundStyle(color.opacity(0.15))
                line(width: 10, upTo: fractionLeft)
                    .foregroundStyle(color.opacity(0.25))
            }
            line(width: Self.width, upTo: fractionLeft)
                .foregroundStyle(color.opacity(isDimmed ? 0.4 : 1))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true) // the digits say the same
    }

    private var color: Color {
        isEnding ? .white : WatchTheme.accent
    }

    /// All widths share the same middle, half the main line's width from the screen's edge.
    private func line(width: CGFloat, upTo end: Double) -> some View {
        ScreenEdge(inset: Self.width / 2)
            .trim(from: 0, to: end)
            .stroke(style: StrokeStyle(lineWidth: width, lineCap: .round))
    }
}
