import SwiftUI

/// MoveMate-style look: dark background, lime accent, tinted gradient cards.
enum Theme {
    static let lime = Color(red: 0xC8 / 255, green: 0xF0 / 255, blue: 0x31 / 255)
    /// For things to avoid.
    static let softRed = Color(red: 0xFF / 255, green: 0x8A / 255, blue: 0x7A / 255)
    static let background = Color(red: 0.07, green: 0.07, blue: 0.07)
    static let surface = Color(white: 0.12)
    /// A button on a surface.
    static let control = Color(white: 0.17)

    private static let tints: [Color] = [
        Color(red: 0.30, green: 0.37, blue: 0.08), // lime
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
