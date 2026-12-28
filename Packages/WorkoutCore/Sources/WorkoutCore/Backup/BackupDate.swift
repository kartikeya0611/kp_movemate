import Foundation

/// Dates as a backup writes them: UTC, such as `2026-12-28T14:10:05Z`, with nine decimals when the seconds
/// aren't whole. Reading one back gives the identical `Date`, except for a few values in the one second before
/// 1 January 2001, which can come back different by the tiniest step. No workout date can be there.
///
/// The whole seconds and the fraction are written apart and added again, from the number `Date` itself holds
/// (seconds from 2001), so nothing is lost to rounding on the way (but for that one second).
enum BackupDate {
    static func text(_ date: Date) -> String {
        let seconds = date.timeIntervalSinceReferenceDate
        let whole = seconds.rounded(.down)
        let base = Date(timeIntervalSinceReferenceDate: whole).formatted(.iso8601)
        guard seconds != whole else { return base }
        // Nine decimals give the number back for any date a workout can have. Within a few months of
        // 1 January 2001 a `Date` is finer than that, so more are written there. In the second before it,
        // even more can't always help, because the fraction is counted from the second before.
        let fraction = seconds - whole
        var places = 9
        var digits = String(format: "%.*f", places, fraction)
        while whole + (Double(digits) ?? 0) != seconds, places < 30 {
            places += 1
            digits = String(format: "%.*f", places, fraction)
        }
        // "…05Z" and "0.25…" make "…05.25…Z".
        return "\(base.dropLast())\(digits.dropFirst())Z"
    }

    static func date(_ text: String) -> Date? {
        guard text.hasSuffix("Z") else { return nil }
        let parts = text.dropLast().split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let base = "\(parts[0])Z"
        // Written again and compared, because the parser lets some other spellings through.
        guard let whole = try? Date(base, strategy: .iso8601), whole.formatted(.iso8601) == base else { return nil }
        guard parts.count == 2 else { return whole }
        let digits = parts[1]
        guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }),
              let fraction = Double("0.\(digits)")
        else { return nil }
        return Date(timeIntervalSinceReferenceDate: whole.timeIntervalSinceReferenceDate + fraction)
    }
}
