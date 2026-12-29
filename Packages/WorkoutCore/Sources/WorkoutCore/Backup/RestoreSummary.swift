import Foundation

/// What the preview of a backup says before it is restored.
public struct RestoreSummary: Equatable, Sendable {
    /// "Today, 7:40 pm".
    public var date: String
    public var workouts: String
    /// "Pull, today", or "None".
    public var lastWorkout: String
    public var planDays: String
    public var bodyWeights: String
    /// Whole sentences: which newer backups can't be used and why, and whether an older one holds more.
    public var notes: [String]

    public init(
        date: String, workouts: String, lastWorkout: String, planDays: String, bodyWeights: String, notes: [String]
    ) {
        self.date = date
        self.workouts = workouts
        self.lastWorkout = lastWorkout
        self.planDays = planDays
        self.bodyWeights = bodyWeights
        self.notes = notes
    }

    /// `refused`: a backup the user chose instead of this one, which can't be used. As in `MuseText`, `now` has no
    /// default.
    public init(
        _ candidate: RestoreCandidate, refused: [SkippedBackup] = [], now: Date, calendar: Calendar = .current,
        locale: Locale = .current
    ) {
        func day(_ date: Date) -> String {
            MuseText.dayInSentence(date, now: now, calendar: calendar, locale: locale)
        }
        let counts = candidate.header.counts
        date = MuseText.moment(candidate.header.createdAt, now: now, calendar: calendar, locale: locale)
        workouts = String(counts.workouts)
        lastWorkout = candidate.lastWorkout.map { "\($0.title), \(day($0.date))" } ?? "None"
        planDays = String(counts.planDays)
        bodyWeights = String(counts.bodyMetrics)
        notes = RestoreText.cannotBeUsed(refused + candidate.skipped, now: now, calendar: calendar, locale: locale)
        if let fuller = candidate.fullerDate { notes.append("The backup from \(day(fuller)) has more workouts.") }
    }
}
