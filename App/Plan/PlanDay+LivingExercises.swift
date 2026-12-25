import WorkoutCore

extension PlanDay {
    /// The day's exercises in order, without any that were just deleted. Those are dropped before sorting,
    /// because sorting reads them. The day itself must be alive.
    var livingExercises: [PlanExercise] {
        exercises.filter(\.isAlive).sorted { $0.sortOrder < $1.sortOrder }
    }
}
