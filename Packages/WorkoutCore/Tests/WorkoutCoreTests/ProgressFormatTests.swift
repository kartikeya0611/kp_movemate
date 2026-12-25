import Foundation
import Testing
@testable import WorkoutCore

struct ProgressFormatTests {
    private static let british = Locale(identifier: "en_GB")

    private func calendar(_ zone: String = "Asia/Kolkata") throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        return calendar
    }

    private func date(_ iso: String) throws -> Date {
        try Date(iso, strategy: .iso8601)
    }

    @Test(arguments: [
        ("2026-12-24T06:00:00Z", "2026-12-26T06:00:00Z", "24 Dec"),
        ("2026-01-01T06:00:00Z", "2026-12-31T06:00:00Z", "1 Jan"),
        // A day apart, in different years.
        ("2025-12-31T06:00:00Z", "2026-01-01T06:00:00Z", "31 Dec 2025"),
        ("2025-12-24T06:00:00Z", "2026-12-26T06:00:00Z", "24 Dec 2025"),
        ("2027-01-01T06:00:00Z", "2026-12-31T06:00:00Z", "1 Jan 2027"),
    ])
    func theYearShowsOnlyForAnotherYear(iso: String, now: String, expected: String) throws {
        let text = ProgressFormat.day(
            try date(iso), now: try date(now), calendar: try calendar(), locale: Self.british
        )
        #expect(text == expected)
    }

    /// 31 December, 20:00 in UTC: already 1 January 2026 in Kolkata.
    @Test(arguments: [("Asia/Kolkata", "1 Jan"), ("UTC", "31 Dec 2025")])
    func theYearIsTheOneInTheTimeZone(zone: String, expected: String) throws {
        let text = ProgressFormat.day(
            try date("2025-12-31T20:00:00Z"), now: try date("2026-06-15T06:00:00Z"),
            calendar: try calendar(zone), locale: Self.british
        )
        #expect(text == expected)
    }

    @Test func theLocaleDecidesTheOrder() throws {
        let american = Locale(identifier: "en_US")
        let now = try date("2026-12-26T06:00:00Z")
        let old = try date("2025-12-24T06:00:00Z")
        #expect(ProgressFormat.day(old, now: now, calendar: try calendar(), locale: american) == "Dec 24, 2025")
    }

    @Test func theOtherFormsFollowTheSameRule() throws {
        let now = try date("2026-12-26T06:00:00Z")
        let recent = try date("2026-12-24T06:00:00Z")
        let old = try date("2025-12-24T06:00:00Z")
        let calendar = try calendar()

        #expect(ProgressFormat.spokenDay(recent, now: now, calendar: calendar, locale: Self.british) == "24 December")
        #expect(ProgressFormat.spokenDay(old, now: now, calendar: calendar, locale: Self.british) == "24 December 2025")
        let weekday = ProgressFormat.weekday(recent, now: now, calendar: calendar, locale: Self.british)
        let oldWeekday = ProgressFormat.weekday(old, now: now, calendar: calendar, locale: Self.british)
        #expect(!weekday.contains("2026"))
        #expect(weekday.hasPrefix("Thu") && weekday.hasSuffix("24 Dec"))
        #expect(oldWeekday.hasPrefix("Wed") && oldWeekday.hasSuffix("24 Dec 2025"))
    }

    @Test(arguments: [
        // Under a year: no year, also across New Year.
        ("2025-12-24T06:00:00Z", "2026-01-05T06:00:00Z", ["24 Dec", "5 Jan"]),
        // The same day a year later would read the same, even some hours short of a full year.
        ("2025-03-05T06:00:00Z", "2026-03-05T04:00:00Z", ["5 Mar 2025", "5 Mar"]),
        ("2023-03-05T06:00:00Z", "2025-04-01T06:00:00Z", ["5 Mar 2023", "1 Apr 2025"]),
    ])
    func aChartsEndsShowTheYearOnlyOverAYearApart(start: String, end: String, expected: [String]) throws {
        let ends = try [date(start), date(end)]
        let calendar = try calendar()
        let now = try date("2026-06-15T06:00:00Z")
        let texts = ends.map {
            ProgressFormat.axisDay(
                $0, in: ends[0]...ends[1], now: now, calendar: calendar, locale: Self.british
            )
        }
        #expect(texts == expected)
    }
}
