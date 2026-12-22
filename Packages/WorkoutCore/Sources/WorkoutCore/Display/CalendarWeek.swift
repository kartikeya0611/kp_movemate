import Foundation

/// The Monday-to-Sunday week used by the home screen's week strip.
public enum CalendarWeek {
    /// The seven days (each at the start of the day) of the Monday-based week containing `date`.
    public static func days(containing date: Date, calendar: Calendar = .current) -> [Date] {
        var calendar = calendar
        calendar.firstWeekday = 2 // Monday
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: date) else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: interval.start) }
    }
}
