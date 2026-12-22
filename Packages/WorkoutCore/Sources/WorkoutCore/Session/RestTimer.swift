import Foundation

/// The rest countdown after a ticked set. Pure value logic: the UI asks it for the time left
/// (from a `TimelineView`), so there is no `Timer` in here. Codable so it can be saved across a relaunch.
public struct RestTimer: Codable, Equatable, Sendable {
    /// The set whose tick started this rest.
    public let setID: UUID
    public let endsAt: Date
    /// What comes next, for the bar ("Set 3 · Lat Pulldown").
    public let nextLabel: String

    public init(setID: UUID, startedAt: Date, seconds: Int, nextLabel: String) {
        self.setID = setID
        self.endsAt = startedAt.addingTimeInterval(TimeInterval(seconds))
        self.nextLabel = nextLabel
    }

    private init(setID: UUID, endsAt: Date, nextLabel: String) {
        self.setID = setID
        self.endsAt = endsAt
        self.nextLabel = nextLabel
    }

    /// Seconds left at `date`, never below 0.
    public func remaining(at date: Date) -> TimeInterval {
        max(0, endsAt.timeIntervalSince(date))
    }

    /// The same rest lengthened (or shortened, with a negative number); the end never moves before `now`.
    public func adding(seconds: Int, now: Date) -> RestTimer {
        let moved = endsAt.addingTimeInterval(TimeInterval(seconds))
        return RestTimer(setID: setID, endsAt: max(now, moved), nextLabel: nextLabel)
    }

    public func isFinished(at date: Date) -> Bool {
        remaining(at: date) <= 0
    }
}
