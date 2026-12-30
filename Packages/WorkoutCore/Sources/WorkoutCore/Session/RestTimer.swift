import Foundation

/// Which device a rest belongs to. Only the owner schedules the "Rest over" alert.
public enum RestOwner: String, Codable, Sendable {
    case phone, watch
}

/// The rest countdown after a ticked set. Pure value logic: the UI asks it for the time left
/// (from a `TimelineView`), so there is no `Timer` in here. Codable so it can be saved across a relaunch
/// and sent between phone and Watch.
public struct RestTimer: Codable, Equatable, Sendable {
    /// The set whose tick started this rest.
    public let setID: UUID
    public let startedAt: Date
    public let endsAt: Date
    /// What comes next, for the bar ("Set 3 · Lat Pulldown").
    public let nextLabel: String
    public let owner: RestOwner
    /// When the rest was started or its end last moved, so an older change can't undo a newer one.
    public let changedAt: Date

    public init(setID: UUID, startedAt: Date, seconds: Int, nextLabel: String, owner: RestOwner = .phone) {
        self.setID = setID
        self.startedAt = startedAt
        self.endsAt = startedAt.addingTimeInterval(TimeInterval(seconds))
        self.nextLabel = nextLabel
        self.owner = owner
        self.changedAt = startedAt
    }

    private init(setID: UUID, startedAt: Date, endsAt: Date, nextLabel: String, owner: RestOwner, changedAt: Date) {
        self.setID = setID
        self.startedAt = startedAt
        self.endsAt = endsAt
        self.nextLabel = nextLabel
        self.owner = owner
        self.changedAt = changedAt
    }

    /// The text of the "Rest over" alert: what comes next, if anything.
    public var alertBody: String {
        nextLabel.isEmpty ? "Rest over" : "next: \(nextLabel)"
    }

    /// Seconds left at `date`, never below 0.
    public func remaining(at date: Date) -> TimeInterval {
        max(0, endsAt.timeIntervalSince(date))
    }

    /// The share of the whole rest still to go at `date`, from 1 down to 0 (for the edge line).
    /// Adding time lengthens the whole. A rest with no length has nothing left.
    public func fractionLeft(at date: Date) -> Double {
        let length = endsAt.timeIntervalSince(startedAt)
        guard length > 0 else { return 0 }
        return min(1, remaining(at: date) / length)
    }

    /// The share of the whole rest already over at `date`, from 0 up to 1.
    public func fractionDone(at date: Date) -> Double {
        1 - fractionLeft(at: date)
    }

    /// The same rest lengthened (or shortened, with a negative number); the end never moves before `now`.
    public func adding(seconds: Int, now: Date) -> RestTimer {
        ending(at: endsAt.addingTimeInterval(TimeInterval(seconds)), changedAt: now)
    }

    /// The same rest ending at `date`, changed at `changedAt`; the end never moves before the change.
    public func ending(at date: Date, changedAt: Date) -> RestTimer {
        RestTimer(
            setID: setID, startedAt: startedAt, endsAt: max(changedAt, date),
            nextLabel: nextLabel, owner: owner, changedAt: changedAt
        )
    }

    public func isFinished(at date: Date) -> Bool {
        remaining(at: date) <= 0
    }
}
