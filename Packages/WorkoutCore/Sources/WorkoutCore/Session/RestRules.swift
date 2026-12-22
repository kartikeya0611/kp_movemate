import Foundation

/// Whether ticking a set starts the rest countdown, and for how long.
public enum RestRules {
    /// Seconds of rest after ticking `set`, or nil when no rest starts:
    /// the left row of a unilateral pair (rest starts after the right row), drop sets, cardio,
    /// and exercises with no rest (`restSeconds <= 0`). Warm-ups do start rest.
    public static func restSeconds(afterTicking set: WorkoutSet) -> Int? {
        guard set.side != .left, set.setType != .drop, let item = set.workoutExercise else { return nil }
        guard (item.exercise ?? set.exercise)?.kind != .cardio else { return nil }
        return item.restSeconds > 0 ? item.restSeconds : nil
    }
}
