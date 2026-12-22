import Foundation
import SwiftData

/// Version 1 of the stored data, exactly as slice 1 shipped it. FROZEN: never edit these classes.
/// The live classes moved on to V2; SwiftData uses these copies to recognise a V1 store on disk
/// and migrate it. Changing a stored property here would stop the phone's store from opening.
/// The enums `WorkoutSource`, `SetType` and `Side` are part of V1's frozen shape: never change their raw values.
/// `Tests/WorkoutCoreTests/Fixtures/slice1.store` (written by slice 1's code) guards these copies.
public enum WorkoutSchemaV1: VersionedSchema {
    public static let versionIdentifier = Schema.Version(1, 0, 0)
    public static var models: [any PersistentModel.Type] {
        [Exercise.self, PlanDay.self, PlanExercise.self, Workout.self, WorkoutSet.self, BodyMetric.self]
    }
}

extension WorkoutSchemaV1 {
    /// One exercise in the library, such as "Lat Pulldown". Shared by plan days and logged sets.
    @Model
    public final class Exercise {
        public var id: UUID = UUID()
        public var name: String
        public var primaryMuscles: [String]
        public var equipment: String
        /// Bundled demo clip name (slice 5); nil until a licensed clip exists.
        public var demoVideoName: String?
        public var formCues: [String]
        public var isUnilateral: Bool
        public var defaultRestSeconds: Int

        /// Cardio when the muscles list says so (for example the treadmill walk).
        public var kind: ExerciseKind {
            primaryMuscles.contains("cardio") ? .cardio : .strength
        }

        public init(
            name: String,
            primaryMuscles: [String],
            equipment: String,
            demoVideoName: String? = nil,
            formCues: [String],
            isUnilateral: Bool,
            defaultRestSeconds: Int
        ) {
            self.name = name
            self.primaryMuscles = primaryMuscles
            self.equipment = equipment
            self.demoVideoName = demoVideoName
            self.formCues = formCues
            self.isUnilateral = isUnilateral
            self.defaultRestSeconds = defaultRestSeconds
        }
    }
}

extension WorkoutSchemaV1 {
    /// A day in the training plan, such as "Pull".
    @Model
    public final class PlanDay {
        public var id: UUID = UUID()
        public var name: String
        public var sortOrder: Int
        public var notes: String?
        @Relationship(deleteRule: .cascade, inverse: \PlanExercise.planDay)
        public var exercises: [PlanExercise] = []

        /// The day's exercises in plan order.
        public var sortedExercises: [PlanExercise] {
            exercises.sorted { $0.sortOrder < $1.sortOrder }
        }

        public init(name: String, sortOrder: Int, notes: String?) {
            self.name = name
            self.sortOrder = sortOrder
            self.notes = notes
        }
    }
}

extension WorkoutSchemaV1 {
    /// An exercise as it appears in one plan day: its targets and rest.
    @Model
    public final class PlanExercise {
        public var id: UUID = UUID()
        public var planDay: PlanDay?
        public var exercise: Exercise?
        public var sortOrder: Int
        public var targetSets: Int
        /// Nil for cardio (for example the treadmill walk).
        public var repRangeLow: Int?
        public var repRangeHigh: Int?
        public var restSeconds: Int
        public var notes: String
        public var supersetGroup: Int?

        public init(
            exercise: Exercise?,
            sortOrder: Int,
            targetSets: Int,
            repRangeLow: Int?,
            repRangeHigh: Int?,
            restSeconds: Int,
            notes: String,
            supersetGroup: Int? = nil
        ) {
            self.exercise = exercise
            self.sortOrder = sortOrder
            self.targetSets = targetSets
            self.repRangeLow = repRangeLow
            self.repRangeHigh = repRangeHigh
            self.restSeconds = restSeconds
            self.notes = notes
            self.supersetGroup = supersetGroup
        }
    }
}

extension WorkoutSchemaV1 {
    /// One training session, from a plan day or ad hoc.
    @Model
    public final class Workout {
        public var id: UUID = UUID()
        /// Nil for ad-hoc sessions (and imported history from older routines).
        public var planDay: PlanDay?
        public var title: String
        public var startedAt: Date
        public var finishedAt: Date?
        public var durationMinutes: Int?
        public var source: WorkoutSource
        public var notes: String?
        @Relationship(deleteRule: .cascade, inverse: \WorkoutSet.workout)
        public var sets: [WorkoutSet] = []

        public init(
            planDay: PlanDay?,
            title: String,
            startedAt: Date,
            finishedAt: Date? = nil,
            durationMinutes: Int? = nil,
            source: WorkoutSource,
            notes: String? = nil
        ) {
            self.planDay = planDay
            self.title = title
            self.startedAt = startedAt
            self.finishedAt = finishedAt
            self.durationMinutes = durationMinutes
            self.source = source
            self.notes = notes
        }
    }
}

extension WorkoutSchemaV1 {
    /// One logged set. Unilateral exercises log two rows (left and right) with the same `setIndex`.
    @Model
    public final class WorkoutSet {
        public var id: UUID = UUID()
        public var workout: Workout?
        public var exercise: Exercise?
        public var setIndex: Int
        public var setType: SetType
        /// Kilograms; nil for bodyweight.
        public var weightKg: Double?
        /// Nil for cardio.
        public var reps: Int?
        public var side: Side?
        // Cardio only.
        public var durationMinutes: Double?
        public var speedKmh: Double?
        public var inclinePercent: Double?
        public var completedAt: Date?
        public var targetRestSeconds: Int?
        public var actualRestSeconds: Int?

        public init(
            exercise: Exercise?,
            setIndex: Int,
            setType: SetType = .normal,
            weightKg: Double? = nil,
            reps: Int? = nil,
            side: Side? = nil,
            durationMinutes: Double? = nil,
            speedKmh: Double? = nil,
            inclinePercent: Double? = nil,
            completedAt: Date? = nil,
            targetRestSeconds: Int? = nil,
            actualRestSeconds: Int? = nil
        ) {
            self.exercise = exercise
            self.setIndex = setIndex
            self.setType = setType
            self.weightKg = weightKg
            self.reps = reps
            self.side = side
            self.durationMinutes = durationMinutes
            self.speedKmh = speedKmh
            self.inclinePercent = inclinePercent
            self.completedAt = completedAt
            self.targetRestSeconds = targetRestSeconds
            self.actualRestSeconds = actualRestSeconds
        }
    }
}

extension WorkoutSchemaV1 {
    /// A body measurement (weight now, waist optional).
    @Model
    public final class BodyMetric {
        public var id: UUID = UUID()
        public var measuredAt: Date
        public var weightKg: Double
        public var waistCm: Double?

        public init(measuredAt: Date, weightKg: Double, waistCm: Double? = nil) {
            self.measuredAt = measuredAt
            self.weightKg = weightKg
            self.waistCm = waistCm
        }
    }
}
