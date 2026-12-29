import Foundation

/// One month of the calendar, laid out in weeks that start on Monday.
public struct CalendarMonth: Hashable, Sendable {
    /// The start of the month's first day.
    public let start: Date

    public init(containing date: Date, calendar: Calendar = .current) {
        start = calendar.dateInterval(of: .month, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    /// From the start of the month to the start of the next.
    public func interval(calendar: Calendar = .current) -> DateInterval {
        calendar.dateInterval(of: .month, for: start) ?? DateInterval(start: start, duration: 0)
    }

    /// Seven a row, Monday first, each date at the start of its day; nil outside the month.
    public func weeks(calendar: Calendar = .current) -> [[Date?]] {
        // Weekdays are numbered from Sunday = 1, whatever day the region starts its week on.
        let blanksBefore = (calendar.component(.weekday, from: start) + 5) % 7
        var cells: [Date?] = Array(repeating: nil, count: blanksBefore)
        for offset in 0..<(calendar.range(of: .day, in: .month, for: start)?.count ?? 0) {
            let date = calendar.date(byAdding: .day, value: offset, to: start)
            cells.append(date.map { calendar.startOfDay(for: $0) })
        }
        cells += Array(repeating: nil, count: (7 - cells.count % 7) % 7)
        return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
    }

    public func adding(months: Int, calendar: Calendar = .current) -> CalendarMonth {
        let date = calendar.date(byAdding: .month, value: months, to: start) ?? start
        return CalendarMonth(containing: date, calendar: calendar)
    }
}

/// The workouts to mark on the calendar.
@MainActor
public enum CalendarDays {
    /// Finished workouts by the start of the day they started on, each list in order of start. Two that started at the
    /// same moment go by their ID, so they never swap places.
    public static func byDay(_ workouts: [Workout], calendar: Calendar = .current) -> [Date: [Workout]] {
        let finished = workouts.filter { $0.isAlive && $0.isFinished }.sorted {
            ($0.startedAt, $0.id.uuidString) < ($1.startedAt, $1.id.uuidString)
        }
        return Dictionary(grouping: finished) { calendar.startOfDay(for: $0.startedAt) }
    }
}
