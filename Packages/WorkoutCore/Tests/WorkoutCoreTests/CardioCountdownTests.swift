import Foundation
import Testing
@testable import WorkoutCore

struct CardioCountdownTests {
    private let t = Date(timeIntervalSince1970: 1_800_000_000)

    private func countdown(minutes: Double = 15, name: String = "Treadmill Walk") -> CardioCountdown {
        CardioCountdown(setID: UUID(), startedAt: t, minutes: minutes, exerciseName: name)
    }

    @Test func endsAfterItsMinutes() {
        let c = countdown()
        #expect(c.endsAt == t + 900)
        #expect(c.remaining(at: t + 640) == 260)
        #expect(c.remaining(at: t + 5000) == 0)
        #expect(!c.isFinished(at: t + 899))
        #expect(c.isFinished(at: t + 900))
    }

    @Test func minutesDoneRoundsToTheNearestMinuteAndStopsAtTheGoal() {
        let c = countdown()
        #expect(c.minutesDone(at: t + 29) == nil)
        #expect(c.minutesDone(at: t + 30) == 1)
        #expect(c.minutesDone(at: t + 640) == 11)      // 10:40
        #expect(c.minutesDone(at: t + 899) == 15)
        #expect(c.minutesDone(at: t + 5000) == 15)

        let half = countdown(minutes: 7.5)
        #expect(half.minutesDone(at: t + 449) == 7)    // 7:29
        #expect(half.minutesDone(at: t + 450) == 7.5)

        let tiny = countdown(minutes: 0.05)
        #expect(tiny.minutesDone(at: t + 3) == 0.05)   // run out
    }

    @Test func fractionDone() {
        let c = countdown()
        #expect(c.fractionDone(at: t) == 0)
        #expect(c.fractionDone(at: t + 450) == 0.5)
        #expect(c.fractionDone(at: t + 900) == 1)
        #expect(c.fractionDone(at: t - 60) == 0)
        #expect(c.fractionDone(at: t + 86_400) == 1)

        let long = countdown(minutes: 90)
        #expect(long.fractionDone(at: t + 2700) == 0.5)
        #expect(long.fractionDone(at: t + 3600) == 1 - 1800.0 / 5400.0)
    }

    @Test(arguments: [0, -5] as [Double])
    func fractionDoneOfACountdownWithNoLengthIsOne(minutes: Double) {
        let c = countdown(minutes: minutes)
        #expect(c.fractionDone(at: t - 1000) == 1)
        #expect(c.fractionDone(at: t) == 1)
        #expect(c.fractionDone(at: t + 1000) == 1)
    }

    @Test func wordsForAWalk() {
        let c = countdown()
        #expect(c.word == "Walk")
        #expect(c.doneTitle == "Walk done")
        #expect(c.keepGoingTitle == "Keep walking")
        #expect(c.finishWithoutTitle == "Finish without the walk")
        #expect(c.alertBody == "15 min · Treadmill Walk")
        #expect(countdown(name: "Incline WALKING").word == "Walk")
    }

    @Test func wordsForOtherCardio() {
        let bike = countdown(minutes: 7.5, name: "Stationary Bike")
        #expect(bike.word == "Cardio")
        #expect(bike.doneTitle == "Cardio done")
        #expect(bike.keepGoingTitle == "Keep going")
        #expect(bike.finishWithoutTitle == "Finish without the cardio")
        #expect(bike.alertBody == "7.5 min · Stationary Bike")
    }

    @Test(arguments: [nil, 0, -1, 241] as [Double?])
    func cannotStart(minutes: Double?) {
        #expect(!CardioCountdown.canStart(minutes: minutes))
    }

    @Test(arguments: [0.05, 15, 240] as [Double])
    func canStart(minutes: Double) {
        #expect(CardioCountdown.canStart(minutes: minutes))
    }
}
