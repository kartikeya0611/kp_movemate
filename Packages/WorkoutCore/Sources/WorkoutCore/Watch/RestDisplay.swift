import Foundation

/// How the Watch's rest screen shows the time left, and when it needs to redraw.
public enum RestDisplay {
    /// "1:24", or "2 min" without seconds. Rounded up, so it reaches zero only when the rest is over.
    public static func clock(_ remaining: TimeInterval, showsSeconds: Bool) -> String {
        guard showsSeconds else { return "\(wholeMinutes(remaining)) min" }
        let total = wholeSeconds(remaining)
        let seconds = total % 60
        return "\(total / 60):\(seconds < 10 ? "0" : "")\(seconds)"
    }

    /// What VoiceOver reads for the clock: "Rest, 1 minute 24 seconds left".
    public static func spoken(_ remaining: TimeInterval, showsSeconds: Bool) -> String {
        guard showsSeconds else { return "Rest, \(count(wholeMinutes(remaining), "minute")) left" }
        let total = wholeSeconds(remaining)
        var parts: [String] = []
        if total >= 60 { parts.append(count(total / 60, "minute")) }
        if total % 60 > 0 || total == 0 { parts.append(count(total % 60, "second")) }
        return "Rest, \(parts.joined(separator: " ")) left"
    }

    /// Whether these are the last 10 seconds, when the edge line is orange.
    public static func isEnding(_ remaining: TimeInterval) -> Bool {
        wholeSeconds(remaining) <= 10
    }

    /// When to redraw: at once, then each time the clock changes, up to and including `endsAt`.
    /// `lowFrequency` is for a lowered wrist: only the full minutes, until the last one.
    public static func updateDates(from start: Date, endsAt: Date, lowFrequency: Bool) -> [Date] {
        let laterSeconds = stride(from: wholeSeconds(endsAt.timeIntervalSince(start)) - 1, through: 0, by: -1)
        let shownSeconds = laterSeconds.filter { !lowFrequency || $0 < 60 || $0 % 60 == 0 }
        // Counted back from the end, so every update falls exactly where the clock changes.
        return [start] + shownSeconds.map { endsAt.addingTimeInterval(-TimeInterval($0)) }
    }

    // MARK: - Helpers

    /// Rounded up, except for a sliver over a whole second. Dates aren't exact to the last digit, and without this
    /// 83.0000001 would show as 84: one second twice, the next one never.
    private static func wholeSeconds(_ remaining: TimeInterval) -> Int {
        max(0, Int((remaining - 0.001).rounded(.up)))
    }

    private static func wholeMinutes(_ remaining: TimeInterval) -> Int {
        (wholeSeconds(remaining) + 59) / 60
    }

    private static func count(_ number: Int, _ unit: String) -> String {
        "\(number) \(unit)\(number == 1 ? "" : "s")"
    }
}
