import Foundation

/// Dates as the Progress screens show and speak them, in the user's locale.
enum ProgressFormat {
    /// "24 Dec".
    static func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated))
    }

    /// "24 December", for VoiceOver.
    static func spokenDay(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.wide))
    }
}
