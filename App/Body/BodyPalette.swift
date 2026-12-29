import SwiftUI

/// The greys of the body: darker on the app's background, lighter on a card so they stand out from it.
enum BodyPalette: Hashable {
    case onBackground, onCard

    var figure: Color {
        switch self {
        case .onBackground: Color(red: 0x23 / 255, green: 0x2B / 255, blue: 0x35 / 255)
        case .onCard: Color(red: 0x3A / 255, green: 0x46 / 255, blue: 0x54 / 255)
        }
    }

    var muscles: Color {
        switch self {
        case .onBackground: Color(red: 0x36 / 255, green: 0x41 / 255, blue: 0x4E / 255)
        case .onCard: Color(red: 0x55 / 255, green: 0x63 / 255, blue: 0x6F / 255)
        }
    }
}
