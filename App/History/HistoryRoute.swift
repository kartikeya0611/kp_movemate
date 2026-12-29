import WorkoutCore

/// The screens that open from the History tab.
enum HistoryRoute: Hashable {
    case workout(Workout)
    case backup
    case calendar
}
