import WorkoutCore

/// The screens that open from the Plan tab.
enum PlanRoute: Hashable {
    case day(PlanDay)
    case calendar
    case muscles
    case workout(Workout)
}
