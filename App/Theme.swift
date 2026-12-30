import SwiftUI

/// The look: a near-black blue background, orange accent, flat cards.
enum Theme {
    static let accent = Color(red: 0xFF / 255, green: 0x6A / 255, blue: 0x3D / 255)
    /// Text and marks on the accent.
    static let onAccent = Color(red: 0x1A / 255, green: 0x07 / 255, blue: 0x00 / 255)
    /// Warm text, a paler accent.
    static let warm = Color(red: 0xFF / 255, green: 0xB0 / 255, blue: 0x8F / 255)
    /// A muscle while it fills or flashes, paler than `warm`.
    static let pale = Color(red: 0xFF / 255, green: 0xD6 / 255, blue: 0xC4 / 255)
    static let secondaryText = Color(red: 0x9A / 255, green: 0xA7 / 255, blue: 0xB5 / 255)
    static let bright = Color(red: 0xE6 / 255, green: 0xED / 255, blue: 0xF5 / 255)
    static let background = Color(red: 0x0D / 255, green: 0x10 / 255, blue: 0x14 / 255)
    static let surface = Color(red: 0x18 / 255, green: 0x1D / 255, blue: 0x24 / 255)
    /// A button on a surface.
    static let control = Color(red: 0x23 / 255, green: 0x2B / 255, blue: 0x35 / 255)
    /// Something on top of a control.
    static let raised = Color(red: 0x2A / 255, green: 0x32 / 255, blue: 0x3D / 255)
    /// The part of a rest or walk bar already passed, on `control`. White and secondary text stay readable on it.
    static let countdownFill = Color(red: 0x5A / 255, green: 0x2C / 255, blue: 0x1E / 255)
    /// A chart's bars for the weeks before this one.
    static let earlierBar = Color(red: 0x43 / 255, green: 0x4E / 255, blue: 0x5B / 255)
    /// For things to avoid.
    static let softRed = Color(red: 0xFF / 255, green: 0x8A / 255, blue: 0x7A / 255)
}
