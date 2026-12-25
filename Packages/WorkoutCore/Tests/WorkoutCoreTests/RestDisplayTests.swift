import Foundation
import Testing
@testable import WorkoutCore

struct RestDisplayTests {
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    /// How many seconds are left at each update of a rest with `remaining` seconds to go.
    private func secondsLeft(remaining: TimeInterval, lowFrequency: Bool) -> [TimeInterval] {
        let endsAt = t0.addingTimeInterval(remaining)
        return RestDisplay.updateDates(from: t0, endsAt: endsAt, lowFrequency: lowFrequency)
            .map { endsAt.timeIntervalSince($0) }
    }

    // MARK: - Clock

    @Test func clockRoundsUp() {
        #expect(RestDisplay.clock(83.4, showsSeconds: true) == "1:24")
        #expect(RestDisplay.clock(0, showsSeconds: true) == "0:00")
        #expect(RestDisplay.clock(83.4, showsSeconds: false) == "2 min")
    }

    @Test func clockPadsSecondsAndCountsPastTenMinutes() {
        #expect(RestDisplay.clock(8, showsSeconds: true) == "0:08")
        #expect(RestDisplay.clock(605, showsSeconds: true) == "10:05")
    }

    @Test func clockWithoutSecondsOnWholeMinutes() {
        #expect(RestDisplay.clock(120, showsSeconds: false) == "2 min")
        #expect(RestDisplay.clock(60, showsSeconds: false) == "1 min")
        #expect(RestDisplay.clock(0, showsSeconds: false) == "0 min")
    }

    // MARK: - Spoken

    @Test(arguments: [
        (84, "Rest, 1 minute 24 seconds left"),
        (121, "Rest, 2 minutes 1 second left"),
        (120, "Rest, 2 minutes left"),
        (60, "Rest, 1 minute left"),
        (24, "Rest, 24 seconds left"),
        (1, "Rest, 1 second left"),
        (0, "Rest, 0 seconds left"),
    ])
    func spoken(remaining: TimeInterval, text: String) {
        #expect(RestDisplay.spoken(remaining, showsSeconds: true) == text)
    }

    @Test func spokenWithoutSeconds() {
        #expect(RestDisplay.spoken(83.4, showsSeconds: false) == "Rest, 2 minutes left")
        #expect(RestDisplay.spoken(42, showsSeconds: false) == "Rest, 1 minute left")
    }

    // MARK: - Last 10 seconds

    @Test func endingStartsWhenTheClockShowsTen() {
        #expect(!RestDisplay.isEnding(10.5))
        #expect(RestDisplay.isEnding(10))
        #expect(RestDisplay.isEnding(0))
    }

    // MARK: - Updates

    @Test func normalUpdatesEverySecond() {
        let endsAt = t0.addingTimeInterval(90)
        let dates = RestDisplay.updateDates(from: t0, endsAt: endsAt, lowFrequency: false)
        #expect(dates.count == 91)
        #expect(dates.first == t0)
        #expect(dates.last == endsAt)
        #expect(zip(dates, dates.dropFirst()).allSatisfy { $1.timeIntervalSince($0) == 1 })
    }

    @Test func wristDownUpdatesEveryMinute() {
        let expected = [150, 120] + stride(from: 60.0, through: 0, by: -1)
        #expect(secondsLeft(remaining: 150, lowFrequency: true) == expected)
    }

    @Test func wristDownBetweenFullMinutes() {
        let expected = [83.4] + stride(from: 60.0, through: 0, by: -1)
        let updates = secondsLeft(remaining: 83.4, lowFrequency: true)
        #expect(updates.count == expected.count)
        // Dates aren't exact to the last digit.
        #expect(zip(updates, expected).allSatisfy { abs($0 - $1) < 0.001 })
    }

    @Test func updatesAtOnceAndThenWhenTheClockChanges() {
        #expect(secondsLeft(remaining: 2.5, lowFrequency: false) == [2.5, 2, 1, 0])
    }

    @Test func finishedRestUpdatesOnce() {
        #expect(secondsLeft(remaining: 0, lowFrequency: false) == [0])
        #expect(secondsLeft(remaining: -5, lowFrequency: false) == [-5])
    }

    /// Dates are stored in binary, so "83 seconds before the end" can come out a hair more or less than 83.
    @Test(arguments: [0.1, 0.123_456_7, 0.333_333_3, 0.7, 0.999_999_9])
    func everySecondShowsOnce(fraction: TimeInterval) {
        let start = t0.addingTimeInterval(fraction)
        let endsAt = start.addingTimeInterval(180)
        let dates = RestDisplay.updateDates(from: start, endsAt: endsAt, lowFrequency: false)
        let shown = dates.map { RestDisplay.clock(endsAt.timeIntervalSince($0), showsSeconds: true) }
        let expected = (0...180).reversed().map { RestDisplay.clock(TimeInterval($0), showsSeconds: true) }
        #expect(shown == expected)
    }
}
