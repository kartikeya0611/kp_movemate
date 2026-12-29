import Foundation

/// The Monday-to-Sunday week, whatever day the region starts its week on.
public enum CalendarWeek {
    /// From Monday 0:00 of the week containing `date` to the next Monday.
    public static func interval(containing date: Date, calendar: Calendar = .current) -> DateInterval {
        var calendar = calendar
        calendar.firstWeekday = 2 // Monday
        return calendar.dateInterval(of: .weekOfYear, for: date)
            ?? DateInterval(start: calendar.startOfDay(for: date), duration: 7 * 24 * 60 * 60)
    }

    /// The seven days (each at the start of the day) of the Monday-based week containing `date`.
    public static func days(containing date: Date, calendar: Calendar = .current) -> [Date] {
        let start = interval(containing: date, calendar: calendar).start
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }
}
