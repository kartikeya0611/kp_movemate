import Foundation

/// What the phone sends the Watch: the whole workout in progress, so the Watch can carry on offline,
/// plus the running rest. Plain values with no SwiftData, encoded as JSON.
public struct WorkoutSnapshot: Codable, Equatable, Sendable {
    /// The version of this format.
    public static let currentVersion = 1

    public var version: Int
    /// Always increasing, so an older snapshot arriving late can be ignored.
    public var revision: Int
    /// Nil when no workout is in progress.
    public var workout: Info?
    /// The running rest, if any.
    public var rest: RestTimer?
    /// Ids of the Watch commands the phone has applied recently; the Watch stops resending these.
    public var appliedCommandIDs: [UUID]

    public init(
        version: Int = WorkoutSnapshot.currentVersion,
        revision: Int,
        workout: Info? = nil,
        rest: RestTimer? = nil,
        appliedCommandIDs: [UUID] = []
    ) {
        self.version = version
        self.revision = revision
        self.workout = workout
        self.rest = rest
        self.appliedCommandIDs = appliedCommandIDs
    }

    /// The workout in progress.
    public struct Info: Codable, Equatable, Sendable {
        public var id: UUID
        public var title: String
        /// Nil for ad-hoc workouts.
        public var planDayID: UUID?
        public var startedAt: Date
        /// In on-screen order.
        public var exercises: [Slot]

        public init(id: UUID, title: String, planDayID: UUID?, startedAt: Date, exercises: [Slot]) {
            self.id = id
            self.title = title
            self.planDayID = planDayID
            self.startedAt = startedAt
            self.exercises = exercises
        }
    }

    /// One exercise's place in the workout (a `WorkoutExercise`).
    public struct Slot: Codable, Equatable, Sendable {
        public var id: UUID
        public var exerciseID: UUID?
        public var name: String
        public var kind: ExerciseKind
        public var sortOrder: Int
        public var targetSets: Int
        public var repRangeLow: Int?
        public var repRangeHigh: Int?
        public var restSeconds: Int
        public var notes: String
        /// In on-screen order.
        public var rows: [Row]

        public init(
            id: UUID, exerciseID: UUID?, name: String, kind: ExerciseKind, sortOrder: Int, targetSets: Int,
            repRangeLow: Int?, repRangeHigh: Int?, restSeconds: Int, notes: String, rows: [Row]
        ) {
            self.id = id
            self.exerciseID = exerciseID
            self.name = name
            self.kind = kind
            self.sortOrder = sortOrder
            self.targetSets = targetSets
            self.repRangeLow = repRangeLow
            self.repRangeHigh = repRangeHigh
            self.restSeconds = restSeconds
            self.notes = notes
            self.rows = rows
        }
    }

    /// One set row (a `WorkoutSet`).
    public struct Row: Codable, Equatable, Sendable {
        public var id: UUID
        /// The set number shown: its place among the exercise's normal sets.
        public var number: Int
        /// How many normal sets the exercise has; a left/right pair counts once.
        public var setCount: Int
        public var setIndex: Int
        public var rowOrder: Int
        public var type: SetType
        public var side: Side?
        public var values: SetValues
        /// Set when the row is ticked.
        public var completedAt: Date?
        /// Seconds of rest that ticking this row starts, or nil for none. Filled by the phone from `RestRules`.
        public var restAfterTick: Int?
        /// When the numbers last changed, if recorded.
        public var valuesChangedAt: Date?
        /// When the tick last changed, if recorded.
        public var tickChangedAt: Date?

        public init(
            id: UUID, number: Int, setCount: Int, setIndex: Int, rowOrder: Int, type: SetType, side: Side?,
            values: SetValues, completedAt: Date? = nil, restAfterTick: Int? = nil,
            valuesChangedAt: Date? = nil, tickChangedAt: Date? = nil
        ) {
            self.id = id
            self.number = number
            self.setCount = setCount
            self.setIndex = setIndex
            self.rowOrder = rowOrder
            self.type = type
            self.side = side
            self.values = values
            self.completedAt = completedAt
            self.restAfterTick = restAfterTick
            self.valuesChangedAt = valuesChangedAt
            self.tickChangedAt = tickChangedAt
        }
    }
}
