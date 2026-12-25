import Foundation

/// Dates as Progress, History and Import show and speak them, in the user's locale.
/// A date outside the current calendar year also gets its year.
/// `now` has no default: a view must be given it, or its text wouldn't be redrawn when the year changes.
public enum ProgressFormat {
    /// "24 Dec", or "24 Dec 2025".
    public static func day(
        _ date: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current
    ) -> String {
        text(date, style(calendar, locale).day().month(.abbreviated), now: now)
    }

    /// "24 December", or "24 December 2025", for VoiceOver.
    public static func spokenDay(
        _ date: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current
    ) -> String {
        text(date, style(calendar, locale).day().month(.wide), now: now)
    }

    /// "Thu 24 Dec", or "Wed 24 Dec 2025".
    public static func weekday(
        _ date: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current
    ) -> String {
        text(date, style(calendar, locale).weekday(.abbreviated).day().month(.abbreviated), now: now)
    }

    /// A label under a chart of `dates`. Kept short: without a year unless the chart covers a year or more.
    public static func axisDay(
        _ date: Date, in dates: ClosedRange<Date>,
        now: Date, calendar: Calendar = .current, locale: Locale = .current
    ) -> String {
        let firstDay = calendar.startOfDay(for: dates.lowerBound)
        if let yearLater = calendar.date(byAdding: .year, value: 1, to: firstDay), dates.upperBound >= yearLater {
            return day(date, now: now, calendar: calendar, locale: locale)
        }
        return date.formatted(style(calendar, locale).day().month(.abbreviated))
    }

    private static func style(_ calendar: Calendar, _ locale: Locale) -> Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    }

    private static func text(_ date: Date, _ style: Date.FormatStyle, now: Date) -> String {
        let isThisYear = style.calendar.isDate(date, equalTo: now, toGranularity: .year)
        return date.formatted(isThisYear ? style : style.year())
    }
}
