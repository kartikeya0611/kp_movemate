import SwiftUI

/// The look: a near-black blue background, orange accent, tinted gradient cards.
enum Theme {
    static let accent = Color(red: 0xFF / 255, green: 0x6A / 255, blue: 0x3D / 255)
    /// Text and marks on the accent.
    static let onAccent = Color(red: 0x1A / 255, green: 0x07 / 255, blue: 0x00 / 255)
    /// Warm text, a paler accent.
    static let warm = Color(red: 0xFF / 255, green: 0xB0 / 255, blue: 0x8F / 255)
    static let secondaryText = Color(red: 0x9A / 255, green: 0xA7 / 255, blue: 0xB5 / 255)
    static let bright = Color(red: 0xE6 / 255, green: 0xED / 255, blue: 0xF5 / 255)
    static let background = Color(red: 0x0D / 255, green: 0x10 / 255, blue: 0x14 / 255)
    static let surface = Color(red: 0x18 / 255, green: 0x1D / 255, blue: 0x24 / 255)
    /// A button on a surface.
    static let control = Color(red: 0x23 / 255, green: 0x2B / 255, blue: 0x35 / 255)
    /// Something on top of a control.
    static let raised = Color(red: 0x2A / 255, green: 0x32 / 255, blue: 0x3D / 255)
    /// For things to avoid.
    static let softRed = Color(red: 0xFF / 255, green: 0x8A / 255, blue: 0x7A / 255)

    private static let tints: [Color] = [
        Color(red: 0.30, green: 0.37, blue: 0.08), // olive
        Color(red: 0.08, green: 0.26, blue: 0.34), // teal
        Color(red: 0.25, green: 0.13, blue: 0.38), // violet
        Color(red: 0.40, green: 0.26, blue: 0.06), // amber
        Color(red: 0.38, green: 0.10, blue: 0.10)  // red
    ]

    /// A dark gradient for a plan day, cycling through five tints by sort order.
    static func cardGradient(sortOrder: Int) -> LinearGradient {
        let tint = tints[((sortOrder - 1) % tints.count + tints.count) % tints.count]
        return LinearGradient(colors: [tint, surface], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
