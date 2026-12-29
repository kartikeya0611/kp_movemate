/// Which parts of the body were trained, or are about to be. Cardio counts for none.
@MainActor
public enum TrainedParts {
    /// Ticked sets of finished workouts, no warm-ups; a set whose exercise was deleted counts for nothing.
    public static func parts(in workouts: [Workout], targets: MuscleTargets) -> Set<BodyPart> {
        var parts: Set<BodyPart> = []
        for workout in workouts where workout.isAlive && workout.isFinished {
            for set in workout.sets where set.isAlive && set.isCompleted && set.setType != .warmup {
                parts.formUnion(self.parts(of: set.exercise, targets: targets))
            }
        }
        return parts
    }

    /// What the day's exercises target.
    public static func parts(of day: PlanDay, targets: MuscleTargets) -> Set<BodyPart> {
        guard day.isAlive else { return [] }
        var parts: Set<BodyPart> = []
        for item in day.exercises where item.isAlive {
            parts.formUnion(self.parts(of: item.exercise, targets: targets))
        }
        return parts
    }

    private static func parts(of exercise: Exercise?, targets: MuscleTargets) -> Set<BodyPart> {
        guard let exercise, exercise.isAlive, exercise.kind != .cardio else { return [] }
        return targets.target(for: exercise).parts
    }
}
