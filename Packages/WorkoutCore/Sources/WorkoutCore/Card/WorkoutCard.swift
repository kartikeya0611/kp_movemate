import Foundation

/// What the Lock Screen card shows: the rest countdown, if one is running, and what comes next.
public struct WorkoutCard: Codable, Hashable, Sendable {
    /// The card's text.
    public enum Message: Codable, Hashable, Sendable {
        /// The set to do now: "50 kg × 10" and "Set 3 · Lat Pulldown".
        case next(values: String, label: String)
        /// Every set is ticked.
        case allDone
        /// The workout has no sets yet; `title` is its name.
        case noExercises(title: String)
    }

    /// The dates of a running rest.
    public struct Rest: Codable, Hashable, Sendable {
        public let startedAt: Date
        public let endsAt: Date

        public init(startedAt: Date, endsAt: Date) {
            self.startedAt = startedAt
            self.endsAt = endsAt
        }

        /// The range for a countdown. It never traps, even if the end is before the start.
        public var interval: ClosedRange<Date> {
            min(startedAt, endsAt)...endsAt
        }
    }

    public let message: Message
    /// Nil when no rest is running.
    public let rest: Rest?

    public init(message: Message, rest: Rest?) {
        self.message = message
        self.rest = rest
    }

    /// The card for `workout` at `now`. A rest that is already over is left out.
    public init(workout: WorkoutSnapshot.Info, rest: RestTimer?, now: Date) {
        let message: Message = if workout.exercises.allSatisfy(\.rows.isEmpty) {
            .noExercises(title: workout.title)
        } else if let set = SetQueue.current(in: workout.exercises) {
            .next(values: set.valuesText, label: set.nextLabel)
        } else {
            .allDone
        }
        let running = rest.flatMap { $0.isFinished(at: now) ? nil : Rest(startedAt: $0.startedAt, endsAt: $0.endsAt) }
        self.init(message: message, rest: running)
    }
}
