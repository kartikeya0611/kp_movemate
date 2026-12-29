import Foundation

/// Sentences and dates on the Muse screens. As in `ProgressFormat`, `now` has no default.
public enum MuseText {
    // MARK: Dates

    /// "Today", "Yesterday", "24 Dec", or "24 Dec 2025".
    public static func day(
        _ date: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current
    ) -> String {
        switch daysAgo(date, now: now, calendar: calendar) {
        case 0: "Today"
        case 1: "Yesterday"
        default: ProgressFormat.day(date, now: now, calendar: calendar, locale: locale)
        }
    }

    /// "today", "yesterday", or else as `day`: a month keeps its capital.
    static func dayInSentence(
        _ date: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current
    ) -> String {
        let day = day(date, now: now, calendar: calendar, locale: locale)
        return (0...1).contains(daysAgo(date, now: now, calendar: calendar)) ? day.lowercased() : day
    }

    /// "Today, 7:42 pm".
    public static func moment(
        _ date: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current
    ) -> String {
        "\(day(date, now: now, calendar: calendar, locale: locale)), \(time(date, calendar, locale))"
    }

    /// "From Muse, yesterday 9:40 pm".
    public static func received(
        _ date: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current
    ) -> String {
        let day = dayInSentence(date, now: now, calendar: calendar, locale: locale)
        return "From Muse, \(day) \(time(date, calendar, locale))"
    }

    /// "Nothing sent since Monday" within the last 7 days, and "… since 24 Dec" before that.
    public static func nothingSent(
        since date: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current
    ) -> String {
        let isThisWeek = (0..<7).contains(daysAgo(date, now: now, calendar: calendar))
        let day = isThisWeek
            ? date.formatted(
                Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).weekday(.wide))
            : ProgressFormat.day(date, now: now, calendar: calendar, locale: locale)
        return "Nothing sent since \(day)"
    }

    /// Calendar days between the two, negative when `date` is still to come.
    private static func daysAgo(_ date: Date, now: Date, calendar: Calendar) -> Int {
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now))
        return days.day ?? 0
    }

    private static func time(_ date: Date, _ calendar: Calendar, _ locale: Locale) -> String {
        date.formatted(
            Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar, timeZone: calendar.timeZone))
    }

    // MARK: Changes

    /// "Pull updated", "3 days updated", or "Exercises updated" when only the library changed.
    public static func lastChange(days: [String]) -> String {
        switch days.count {
        case 0: "Exercises updated"
        case 1: "\(days[0]) updated"
        default: "\(days.count) days updated"
        }
    }

    /// "Push, Legs and Upper did not change.", or nil without any.
    public static func unchanged(_ days: [String]) -> String? {
        days.isEmpty ? nil : "\(list(days)) did not change."
    }

    /// "Push, Legs and Upper". The screens are in English whatever the phone's language is.
    static func list(_ names: [String]) -> String {
        names.formatted(.list(type: .and).locale(Locale(identifier: "en_GB")))
    }

    /// Stands below the reason a plan couldn't be used. A plan that came with it may have changed the plan.
    public static func sendAgain(after problem: PlanProblem) -> String {
        let request = "Ask Muse to send it again."
        return problem.planWasChanged == false ? "Your plan is unchanged. \(request)" : request
    }

    /// What "Undo Muse's changes?" explains.
    public static func undoQuestion(hasHandEdits: Bool) -> String {
        let effect = "Your plan goes back to how it was before this update."
        return hasHandEdits ? "\(effect) Changes you made to the plan since then will be lost too." : effect
    }

    /// Shown instead of the buttons while a workout is unfinished.
    public static func afterWorkout(canUndo: Bool, canAnswer: Bool) -> String {
        let what = switch (canUndo, canAnswer) {
        case (true, true): "answer or undo"
        case (false, true): "answer"
        default: "undo"
        }
        return "You can \(what) this after the workout."
    }
}
