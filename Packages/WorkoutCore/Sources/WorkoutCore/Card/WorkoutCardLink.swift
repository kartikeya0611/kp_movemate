import Foundation

/// The link a tap on the Lock Screen card opens.
public enum WorkoutCardLink {
    public static let url = URL(string: "workout-card://open")!

    /// Whether `url` came from the card, judged by its scheme.
    public static func matches(_ url: URL) -> Bool {
        url.scheme == Self.url.scheme
    }
}
