import Foundation
import SwiftData

/// One logged set. Unilateral exercises log two rows (left and right) with the same `setIndex`.
@Model
public final class WorkoutSet {
    public var id: UUID = UUID()
    public var workout: Workout?
    /// The exercise slot this row sits in (nil only for rows stored before schema V2).
    public var workoutExercise: WorkoutExercise?
    /// Row position within its exercise, so warm-ups and added sets keep their place.
    public var rowOrder: Int = 0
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

    /// Ticked: the set was done (`completedAt` is set).
    public var isCompleted: Bool { completedAt != nil }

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
