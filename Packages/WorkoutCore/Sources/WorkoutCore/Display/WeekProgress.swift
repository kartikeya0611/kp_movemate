import Foundation

/// What the home screen's week strip shows (Monday to Sunday).
@MainActor
public enum WeekProgress {
    /// How many different plan days were finished this week (Pull twice still counts once; ad-hoc sessions don't count).
    public static func completedPlanDayCount(
        _ workouts: [Workout], weekContaining date: Date, calendar: Calendar = .current
    ) -> Int {
        Set(finished(workouts, inWeekOf: date, calendar: calendar).compactMap { $0.planDay?.id }).count
    }

    /// The days (at start of day) this week with a finished workout, ad-hoc ones included.
    public static func daysWithWorkouts(
        _ workouts: [Workout], weekContaining date: Date, calendar: Calendar = .current
    ) -> Set<Date> {
        Set(finished(workouts, inWeekOf: date, calendar: calendar).map { calendar.startOfDay(for: $0.startedAt) })
    }

    /// The finished workouts that started in the week containing `date`. Deleted ones are skipped.
    static func finished(_ workouts: [Workout], inWeekOf date: Date, calendar: Calendar) -> [Workout] {
        let week = CalendarWeek.interval(containing: date, calendar: calendar)
        // Not `week.contains`: that would take the next Monday at 0:00 too.
        return workouts.filter {
            $0.isAlive && $0.isFinished && $0.startedAt >= week.start && $0.startedAt < week.end
        }
    }
}
