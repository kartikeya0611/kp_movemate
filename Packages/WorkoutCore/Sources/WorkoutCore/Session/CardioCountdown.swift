import Foundation

/// The countdown of a cardio row (a treadmill walk). Pure value logic, like `RestTimer`: the UI asks it
/// for the time left, and it is Codable so it can be saved across a relaunch.
public struct CardioCountdown: Codable, Equatable, Sendable {
    /// The row being counted down.
    public let setID: UUID
    public let startedAt: Date
    /// The goal: how long it counts.
    public let minutes: Double
    public let exerciseName: String

    /// The longest countdown that can be started.
    public static let longestMinutes = 240.0

    public init(setID: UUID, startedAt: Date, minutes: Double, exerciseName: String) {
        self.setID = setID
        self.startedAt = startedAt
        self.minutes = minutes
        self.exerciseName = exerciseName
    }

    public var endsAt: Date { startedAt.addingTimeInterval(minutes * 60) }

    public static func canStart(minutes: Double?) -> Bool {
        guard let minutes else { return false }
        return minutes > 0 && minutes <= longestMinutes
    }

    /// Seconds left at `date`, never below 0.
    public func remaining(at date: Date) -> TimeInterval {
        max(0, endsAt.timeIntervalSince(date))
    }

    public func isFinished(at date: Date) -> Bool {
        remaining(at: date) <= 0
    }

    /// The share of the goal already counted at `date`, from 0 up to 1. No length: 1.
    public func fractionDone(at date: Date) -> Double {
        let length = endsAt.timeIntervalSince(startedAt)
        guard length > 0 else { return 1 }
        return 1 - min(1, remaining(at: date) / length)
    }

    /// The minutes to log if it stops at `date`: to the nearest whole minute, never above the goal, and
    /// exactly the goal from the end on. Nil when it has run for under 30 seconds.
    public func minutesDone(at date: Date) -> Double? {
        if isFinished(at: date) { return minutes }
        let elapsed = date.timeIntervalSince(startedAt)
        guard elapsed >= 30 else { return nil }
        return min(minutes, (elapsed / 60).rounded(.toNearestOrAwayFromZero))
    }

    private var isWalk: Bool { exerciseName.localizedCaseInsensitiveContains("walk") }

    /// What to call it in buttons and titles.
    public var word: String { isWalk ? "Walk" : "Cardio" }

    public var doneTitle: String { "\(word) done" }

    public var keepGoingTitle: String { isWalk ? "Keep walking" : "Keep going" }

    public var finishWithoutTitle: String { "Finish without the \(word.lowercased())" }

    /// The text of the "Walk done" alert: "15 min · Treadmill Walk".
    public var alertBody: String { "\(WorkoutSummary.formatWeight(minutes)) min · \(exerciseName)" }
}
