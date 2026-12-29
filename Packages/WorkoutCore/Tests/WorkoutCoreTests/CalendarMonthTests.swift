import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct CalendarMonthTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        calendar.firstWeekday = 1 // A Sunday-first region: the grid still starts on Monday.
        return calendar
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: hour, minute: minute))!
    }

    private func dayNumbers(_ week: [Date?]) -> [Int?] {
        week.map { day in day.map { calendar.component(.day, from: $0) } }
    }

    @Test func monthsStartOnMondayWithBlanks() {
        let october = CalendarMonth(containing: date(2026, 10, 15), calendar: calendar)
        let weeks = october.weeks(calendar: calendar)

        #expect(october.start == date(2026, 10, 1, hour: 0))
        #expect(weeks.allSatisfy { $0.count == 7 })
        #expect(dayNumbers(weeks[0]) == [nil, nil, nil, 1, 2, 3, 4])
        #expect(dayNumbers(weeks[4]) == [26, 27, 28, 29, 30, 31, nil])
        #expect(weeks.joined().compactMap(\.self).count == 31)
        #expect(weeks.joined().compactMap(\.self).allSatisfy { $0 == calendar.startOfDay(for: $0) })
        #expect(october.interval(calendar: calendar)
            == DateInterval(start: date(2026, 10, 1, hour: 0), end: date(2026, 11, 1, hour: 0)))
    }

    @Test func februaryOf2027HasFourFullRows() {
        let weeks = CalendarMonth(containing: date(2027, 2, 10), calendar: calendar).weeks(calendar: calendar)

        #expect(weeks.count == 4)
        #expect(dayNumbers(weeks[0]) == [1, 2, 3, 4, 5, 6, 7])
        #expect(dayNumbers(weeks[3]) == [22, 23, 24, 25, 26, 27, 28])
    }

    @Test func monthsCrossTheYear() {
        let december = CalendarMonth(containing: date(2026, 12, 31, hour: 23), calendar: calendar)
        let january = december.adding(months: 1, calendar: calendar)

        #expect(january == CalendarMonth(containing: date(2027, 1, 20), calendar: calendar))
        #expect(january.adding(months: -1, calendar: calendar) == december)
    }

    @Test func twoWorkoutsOnOneDayKeepTheirOrder() throws {
        let ctx = try makeContext()
        func workout(_ title: String, at start: Date, finished: Bool = true) -> Workout {
            let workout = Workout(
                planDay: nil, title: title, startedAt: start,
                finishedAt: finished ? start.addingTimeInterval(3600) : nil, source: .app
            )
            ctx.insert(workout)
            return workout
        }
        let evening = workout("Evening", at: date(2026, 12, 27, hour: 23, minute: 30))
        let morning = workout("Morning", at: date(2026, 12, 27, hour: 7))
        let unfinished = workout("Running", at: date(2026, 12, 27, hour: 9), finished: false)
        let gone = workout("Gone", at: date(2026, 12, 26))
        try ctx.save()
        ctx.delete(gone)

        let byDay = CalendarDays.byDay([evening, morning, unfinished, gone], calendar: calendar)

        #expect(Array(byDay.keys) == [date(2026, 12, 27, hour: 0)])
        #expect(byDay[date(2026, 12, 27, hour: 0)]?.map(\.title) == ["Morning", "Evening"])
    }
}
