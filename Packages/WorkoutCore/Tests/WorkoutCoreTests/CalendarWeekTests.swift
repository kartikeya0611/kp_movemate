import Foundation
import Testing
@testable import WorkoutCore

struct CalendarWeekTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return calendar
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: hour))!
    }

    @Test func weekStartsOnMonday() {
        let days = CalendarWeek.days(containing: date(2026, 12, 22), calendar: calendar)
        #expect(days.count == 7)
        #expect(days.map { calendar.component(.day, from: $0) } == [21, 22, 23, 24, 25, 26, 27])
    }

    @Test func sundayBelongsToThePreviousMonday() {
        let days = CalendarWeek.days(containing: date(2026, 12, 27, hour: 23), calendar: calendar)
        #expect(calendar.component(.day, from: days[0]) == 21)
    }

    @Test func spansMonthEnd() {
        let days = CalendarWeek.days(containing: date(2026, 12, 31), calendar: calendar)
        #expect(days.map { calendar.component(.day, from: $0) } == [28, 29, 30, 31, 1, 2, 3])
    }

    @Test func intervalRunsFromMondayToMonday() {
        var sundayFirst = calendar
        sundayFirst.firstWeekday = 1
        let interval = CalendarWeek.interval(containing: date(2026, 12, 27, hour: 23), calendar: sundayFirst)

        #expect(interval == DateInterval(start: date(2026, 12, 21, hour: 0), end: date(2026, 12, 28, hour: 0)))
    }
}
