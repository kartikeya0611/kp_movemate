import Foundation
import SwiftData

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
