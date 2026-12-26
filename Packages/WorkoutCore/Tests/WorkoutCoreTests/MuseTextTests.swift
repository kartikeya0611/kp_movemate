import Foundation
import Testing
@testable import WorkoutCore

struct MuseTextTests {
    private static let british = Locale(identifier: "en_GB")
    /// A Saturday.
    private static let now = "2026-12-26T06:00:00Z"

    private func calendar() throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Kolkata"))
        return calendar
    }

    private func date(_ iso: String) throws -> Date {
        try Date(iso, strategy: .iso8601)
    }

    // MARK: Dates

    @Test(arguments: [
        (MuseTextTests.now, "Today"),
        // Yesterday evening in UTC, but already today in Kolkata.
        ("2026-12-25T19:00:00Z", "Today"),
        ("2026-12-25T06:00:00Z", "Yesterday"),
        ("2026-12-24T06:00:00Z", "24 Dec"),
        ("2025-12-24T06:00:00Z", "24 Dec 2025"),
    ])
    func aDayIsNamedWhenItIsRecent(iso: String, expected: String) throws {
        let text = MuseText.day(
            try date(iso), now: try date(Self.now), calendar: try calendar(), locale: Self.british)
        #expect(text == expected)
    }

    @Test func aMomentHasItsTime() throws {
        let sent = try date("2026-12-25T14:12:00Z")
        let now = try date(Self.now)
        #expect(MuseText.moment(sent, now: now, calendar: try calendar(), locale: Self.british) == "Yesterday, 19:42")
        #expect(MuseText.received(sent, now: now, calendar: try calendar(), locale: Self.british)
            == "From Muse, yesterday 19:42")
        let older = try date("2026-12-24T14:12:00Z")
        #expect(MuseText.received(older, now: now, calendar: try calendar(), locale: Self.british)
            == "From Muse, 24 Dec 19:42")
    }

    /// The weekday for the last 7 days, today included. A week ago has the same name as today, so it gets its date.
    @Test(arguments: [
        ("2026-12-25T05:00:00Z", "Nothing sent since Friday"),
        ("2026-12-21T06:00:00Z", "Nothing sent since Monday"),
        ("2026-12-20T06:00:00Z", "Nothing sent since Sunday"),
        ("2026-12-19T06:00:00Z", "Nothing sent since 19 Dec"),
        ("2025-12-24T06:00:00Z", "Nothing sent since 24 Dec 2025"),
        // The clock was set back since.
        ("2026-12-28T06:00:00Z", "Nothing sent since 28 Dec"),
    ])
    func nothingSentNamesTheWeekdayThenTheDate(iso: String, expected: String) throws {
        let text = MuseText.nothingSent(
            since: try date(iso), now: try date(Self.now), calendar: try calendar(), locale: Self.british)
        #expect(text == expected)
    }

    // MARK: The last change

    @Test func theLastChangeNamesOneDayAndCountsMore() {
        #expect(MuseText.lastChange(days: ["Pull"]) == "Pull updated")
        #expect(MuseText.lastChange(days: ["Pull", "Legs"]) == "2 days updated")
        #expect(MuseText.lastChange(days: []) == "Exercises updated")
    }

    @Test func unchangedDaysAreOneSentence() {
        #expect(MuseText.unchanged(["Push"]) == "Push did not change.")
        #expect(MuseText.unchanged(["Push", "Legs", "Delts + Arms"]) == "Push, Legs and Delts + Arms did not change.")
        #expect(MuseText.unchanged([]) == nil)
    }

    @Test func theUndoQuestionWarnsAboutHandEdits() {
        #expect(MuseText.undoQuestion(hasHandEdits: false)
            == "Your plan goes back to how it was before this update.")
        #expect(MuseText.undoQuestion(hasHandEdits: true)
            == "Your plan goes back to how it was before this update. Changes you made to the plan since then will be lost too.")
    }

    @Test(arguments: [
        (false, "Your plan is unchanged. Ask Muse to send it again."),
        (true, "Ask Muse to send it again."),
        (nil, "Ask Muse to send it again."),
    ] as [(Bool?, String)])
    func thePlanIsOnlyCalledUnchangedWhenItIs(planWasChanged: Bool?, text: String) {
        let problem = PlanProblem(receivedAt: .distantPast, reason: "No days.", planWasChanged: planWasChanged)
        #expect(MuseText.sendAgain(after: problem) == text)
    }

    @Test func duringAWorkoutOneLineSaysWhatHasToWait() {
        #expect(MuseText.afterWorkout(canUndo: true, canAnswer: false) == "You can undo this after the workout.")
        #expect(MuseText.afterWorkout(canUndo: false, canAnswer: true) == "You can answer this after the workout.")
        #expect(MuseText.afterWorkout(canUndo: true, canAnswer: true) == "You can answer or undo this after the workout.")
    }

    // MARK: Connecting

    @Test func aProblemStandsNextToTheFieldItIsAbout() {
        #expect(ConnectProblem(InboxAddressError.notHTTPS).field == .address)
        #expect(ConnectProblem(InboxAddressError.notAnAddress).field == .address)
        #expect(ConnectProblem(InboxAddressError.keyTooShort).field == .key)
        #expect(ConnectProblem(InboxAddressError.keyTooShort).text == InboxAddressError.keyTooShort.errorDescription)
        #expect(ConnectProblem(SendingProblem.keyRefused).field == .key)
        #expect(ConnectProblem(SendingProblem.keyRefused).text.hasPrefix("The inbox refused the key"))
        #expect(ConnectProblem(SendingProblem.notSent(since: .distantPast)).field == nil)
        #expect(ConnectProblem(SendingProblem.addressNotSaved).field == nil)
    }
}
