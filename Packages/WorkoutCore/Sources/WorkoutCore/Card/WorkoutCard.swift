import Foundation

/// What the Lock Screen card shows: the countdown of a rest or a walk, if one is running, what just ended,
/// and what comes next.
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

    /// The dates of a running countdown.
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
    /// The dates of whatever is counting. Nil when nothing is.
    public let rest: Rest?
    /// True when the card is about cardio, running or just ended. Optional, like `heading`, so that a card
    /// made by an older version of the app can still be read.
    public let isCardio: Bool?
    /// What just ended: "Rest over" or "Walk done". Nil otherwise.
    public let heading: String?

    /// Whether the card offers Skip: only a rest can be skipped.
    public var canSkip: Bool { rest != nil && isCardio != true }

    public init(message: Message, rest: Rest?, isCardio: Bool? = nil, heading: String? = nil) {
        self.message = message
        self.rest = rest
        self.isCardio = isCardio
        self.heading = heading
    }

    /// The card for `workout` at `now`. `rest` and `cardio` may each be running or have run out.
    ///
    /// A running walk wins over a running rest, then comes whichever ended last, then plain "Next".
    public init(workout: WorkoutSnapshot.Info, rest: RestTimer?, cardio: CardioCountdown?, now: Date) {
        let rows = workout.exercises.flatMap(\.rows)
        let cardioRow = cardio.flatMap { countdown in rows.first { $0.id == countdown.setID } }

        if let cardio, !cardio.isFinished(at: now) {
            self.init(
                message: .next(values: cardio.exerciseName, label: Self.goalText(cardio, row: cardioRow)),
                rest: Rest(startedAt: cardio.startedAt, endsAt: cardio.endsAt), isCardio: true
            )
            return
        }

        let message: Message = if rows.isEmpty {
            .noExercises(title: workout.title)
        } else if let set = SetQueue.current(in: workout.exercises) {
            .next(values: set.valuesText, label: set.nextLabel)
        } else {
            .allDone
        }
        if let rest, !rest.isFinished(at: now) {
            self.init(message: message, rest: Rest(startedAt: rest.startedAt, endsAt: rest.endsAt))
            return
        }

        // A rest's end is news until the next tick after it, a walk's until its row is ticked. A tick during the rest
        // that starts no new one (a left side, a drop set) changes nothing.
        let endedRest = rest.flatMap { rest in
            let isStillTicked = rows.contains { $0.id == rest.setID && $0.completedAt != nil }
            let hasLaterTick = rows.compactMap(\.completedAt).contains { $0 > rest.endsAt }
            return isStillTicked && !hasLaterTick ? rest : nil
        }
        if let cardio, let cardioRow, cardioRow.completedAt == nil,
           endedRest.map({ cardio.endsAt > $0.endsAt }) ?? true {
            self.init(
                message: .next(values: Self.minutesText(cardio), label: cardio.exerciseName),
                rest: nil, isCardio: true, heading: cardio.doneTitle
            )
        } else {
            self.init(message: message, rest: nil, heading: endedRest == nil ? nil : "Rest over")
        }
    }

    private static func minutesText(_ cardio: CardioCountdown) -> String {
        "\(WorkoutSummary.formatWeight(cardio.minutes)) min"
    }

    /// "15 min · 5.5 km/h · 2%", without the speed or incline the row doesn't have.
    private static func goalText(_ cardio: CardioCountdown, row: WorkoutSnapshot.Row?) -> String {
        var parts = [minutesText(cardio)]
        if let speed = row?.values.speedKmh { parts.append("\(WorkoutSummary.formatWeight(speed)) km/h") }
        if let incline = row?.values.inclinePercent { parts.append("\(WorkoutSummary.formatWeight(incline))%") }
        return parts.joined(separator: " · ")
    }
}
