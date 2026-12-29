import Foundation

/// Sentences on the screens for restoring. What the preview says is in `RestoreSummary`.
public enum RestoreText {
    /// A line of the list of older backups.
    public struct Line: Equatable, Sendable, Identifiable {
        public var fileName: String
        /// "24 Dec", with the time when another one in the list is of the same day.
        public var date: String
        /// "48 workouts".
        public var workouts: String

        public var id: String { fileName }

        public init(fileName: String, date: String, workouts: String) {
            self.fileName = fileName
            self.date = date
            self.workouts = workouts
        }
    }

    public static func lines(
        _ backups: [BackupName], now: Date, calendar: Calendar = .current, locale: Locale = .current
    ) -> [Line] {
        let perDay = Dictionary(grouping: backups) { calendar.startOfDay(for: $0.date) }
        return backups.map { backup in
            let isAlone = perDay[calendar.startOfDay(for: backup.date)]?.count == 1
            let date = isAlone
                ? MuseText.day(backup.date, now: now, calendar: calendar, locale: locale)
                : MuseText.moment(backup.date, now: now, calendar: calendar, locale: locale)
            return Line(fileName: backup.fileName, date: date, workouts: count(backup.workouts, "workout"))
        }
    }

    /// "The backup from 26 Dec can't be used. This backup is damaged." Without a date only the reason. No sentence comes
    /// twice, though several backups can be of the same day.
    public static func cannotBeUsed(
        _ backups: [SkippedBackup], now: Date, calendar: Calendar = .current, locale: Locale = .current
    ) -> [String] {
        backups.reduce(into: []) { sentences, backup in
            let day = backup.date.map { MuseText.dayInSentence($0, now: now, calendar: calendar, locale: locale) }
            let sentence = day.map { "The backup from \($0) can't be used. \(backup.message)" } ?? backup.message
            if !sentences.contains(sentence) { sentences.append(sentence) }
        }
    }

    /// "48 workouts, 5 plan days and 12 body weights."
    public static func restored(_ counts: BackupCounts) -> String {
        "\(count(counts.workouts, "workout")), \(count(counts.planDays, "plan day")) and \(count(counts.bodyMetrics, "body weight"))."
    }

    private static func count(_ number: Int, _ thing: String) -> String {
        "\(number) \(thing)\(number == 1 ? "" : "s")"
    }
}
