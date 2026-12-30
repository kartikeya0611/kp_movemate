import Foundation

/// What the Progress tab shows, as plain values.
public struct ProgressOverview: Hashable, Sendable {
    /// An exercise whose best got better in the last workout.
    public struct NewRecord: Identifiable, Hashable, Sendable {
        /// The exercise's id.
        public let id: UUID
        public let name: String
        /// "55 kg × 11", or in total reps "24 reps".
        public let result: String
        /// "+2.5 kg", or "+2 reps".
        public let gain: String
        /// From the best before to `result`; nil shows only `result`.
        public let count: RecordCount?

        public init(id: UUID, name: String, result: String, gain: String, count: RecordCount? = nil) {
            self.id = id
            self.name = name
            self.result = result
            self.gain = gain
            self.count = count
        }
    }

    public struct LastWorkout: Hashable, Sendable {
        public let title: String
        public let date: Date
        /// Exercises with a ticked set that isn't a warm-up, cardio included.
        public let exerciseCount: Int
        /// In workout order.
        public let records: [NewRecord]

        public init(title: String, date: Date, exerciseCount: Int, records: [NewRecord]) {
            self.title = title
            self.date = date
            self.exerciseCount = exerciseCount
            self.records = records
        }
    }

    /// An exercise that did better in the last 30 days than in the 30 before.
    public struct Improvement: Identifiable, Hashable, Sendable {
        /// The exercise's id.
        public let id: UUID
        public let name: String
        public let gain: String

        public init(id: UUID, name: String, gain: String) {
            self.id = id
            self.name = name
            self.gain = gain
        }
    }

    /// One Monday-to-Sunday week.
    public struct Week: Identifiable, Hashable, Sendable {
        public var id: Date { start }
        /// The start of its Monday.
        public let start: Date
        public let workoutCount: Int

        public init(start: Date, workoutCount: Int) {
            self.start = start
            self.workoutCount = workoutCount
        }
    }

    /// Nil when there is no finished workout yet.
    public let lastWorkout: LastWorkout?
    /// At most 3, biggest first.
    public let improvements: [Improvement]
    /// Always 8, oldest first; the last is this week.
    public let weeks: [Week]
    /// Whether "All exercises" has anything to list.
    public let hasExercises: Bool
    public let latestWeightKg: Double?

    public init(
        lastWorkout: LastWorkout?, improvements: [Improvement], weeks: [Week], hasExercises: Bool,
        latestWeightKg: Double?
    ) {
        self.lastWorkout = lastWorkout
        self.improvements = improvements
        self.weeks = weeks
        self.hasExercises = hasExercises
        self.latestWeightKg = latestWeightKg
    }
}

/// One chip on "All exercises": a plan day, or what was done outside the plan.
public struct ProgressDay: Identifiable, Hashable, Sendable {
    public enum ID: Hashable, Sendable {
        case planDay(UUID), other
    }

    public let id: ID
    /// The plan day's name, or "Other".
    public let name: String

    public init(id: ID, name: String) {
        self.id = id
        self.name = name
    }
}

/// One exercise in the "All exercises" list.
public struct ProgressRow: Identifiable, Hashable, Sendable {
    /// The exercise's id.
    public let id: UUID
    public let name: String
    /// Nil reads "Not done yet".
    public let best: String?

    public init(id: UUID, name: String, best: String?) {
        self.id = id
        self.name = name
        self.best = best
    }
}
