import Foundation
import Testing
@testable import WorkoutCore

struct RestTimerTests {
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)
    let setID = UUID()

    private func timer(seconds: Int = 90) -> RestTimer {
        RestTimer(setID: setID, startedAt: t0, seconds: seconds, nextLabel: "Set 2 · Lat Pulldown")
    }

    @Test func remainingCountsDown() {
        let timer = timer()
        #expect(timer.endsAt == t0.addingTimeInterval(90))
        #expect(timer.remaining(at: t0) == 90)
        #expect(timer.remaining(at: t0.addingTimeInterval(30)) == 60)
        #expect(timer.remaining(at: t0.addingTimeInterval(200)) == 0)
    }

    @Test func addingFifteen() {
        let later = t0.addingTimeInterval(30)
        let longer = timer().adding(seconds: 15, now: later)
        #expect(longer.endsAt == t0.addingTimeInterval(105))
        #expect(longer.remaining(at: later) == 75)
        #expect(longer.setID == setID)
        #expect(longer.nextLabel == "Set 2 · Lat Pulldown")
    }

    @Test func minusFloorsAtNow() {
        let now = t0.addingTimeInterval(80)
        let shorter = timer().adding(seconds: -15, now: now)
        #expect(shorter.endsAt == now)
        #expect(shorter.remaining(at: now) == 0)
        #expect(shorter.isFinished(at: now))
    }

    @Test func finished() {
        let timer = timer()
        #expect(!timer.isFinished(at: t0.addingTimeInterval(89)))
        #expect(timer.isFinished(at: t0.addingTimeInterval(90)))
        #expect(timer.isFinished(at: t0.addingTimeInterval(500)))
    }

    @Test func newRestBelongsToThePhoneAndChangedWhenItStarted() {
        let timer = timer()
        #expect(timer.startedAt == t0)
        #expect(timer.changedAt == t0)
        #expect(timer.owner == .phone)
    }

    @Test func addingKeepsTheStartAndRecordsTheChange() {
        let watch = RestTimer(setID: setID, startedAt: t0, seconds: 90, nextLabel: "", owner: .watch)
        let longer = watch.adding(seconds: 15, now: t0.addingTimeInterval(30))
        #expect(longer.startedAt == t0)
        #expect(longer.changedAt == t0.addingTimeInterval(30))
        #expect(longer.owner == .watch)
    }

    @Test func fractionLeft() {
        let timer = timer()
        #expect(timer.fractionLeft(at: t0) == 1)
        #expect(timer.fractionLeft(at: t0.addingTimeInterval(45)) == 0.5)
        #expect(timer.fractionLeft(at: t0.addingTimeInterval(90)) == 0)
        #expect(timer.fractionLeft(at: t0.addingTimeInterval(-10)) == 1)

        let halfway = t0.addingTimeInterval(45)
        let longer = timer.adding(seconds: 15, now: halfway)
        #expect(longer.fractionLeft(at: halfway) == 60.0 / 105.0)
    }

    @Test func fractionLeftOfAnEmptyRestIsZero() {
        #expect(timer(seconds: 0).fractionLeft(at: t0) == 0)
    }

    @Test func fractionDone() {
        let timer = timer()
        #expect(timer.fractionDone(at: t0) == 0)
        #expect(timer.fractionDone(at: t0.addingTimeInterval(45)) == 0.5)
        #expect(timer.fractionDone(at: t0.addingTimeInterval(90)) == 1)
        #expect(timer.fractionDone(at: t0.addingTimeInterval(-10)) == 0)
        #expect(timer.fractionDone(at: t0.addingTimeInterval(86_400)) == 1)
    }

    @Test func fractionDoneAfterAddingAndTakingAwayTime() {
        let halfway = t0.addingTimeInterval(45)
        let longer = timer().adding(seconds: 15, now: halfway)
        #expect(longer.fractionDone(at: halfway) == 1 - 60.0 / 105.0)

        let shorter = timer().adding(seconds: -15, now: halfway)
        #expect(shorter.fractionDone(at: halfway) == 1 - 30.0 / 75.0)

        let cutShort = timer().adding(seconds: -15, now: t0)
            .adding(seconds: -200, now: t0)
        #expect(cutShort.fractionDone(at: t0) == 1)
    }

    @Test(arguments: [0, -30])
    func fractionDoneOfARestWithNoLengthIsOne(seconds: Int) {
        let timer = timer(seconds: seconds)
        #expect(timer.fractionDone(at: t0.addingTimeInterval(-100)) == 1)
        #expect(timer.fractionDone(at: t0) == 1)
        #expect(timer.fractionDone(at: t0.addingTimeInterval(100)) == 1)
    }

    @Test func endingAtANewTime() {
        let changed = t0.addingTimeInterval(10)
        let moved = timer().ending(at: t0.addingTimeInterval(120), changedAt: changed)
        #expect(moved.endsAt == t0.addingTimeInterval(120))
        #expect(moved.changedAt == changed)
        #expect(moved.startedAt == t0)
        #expect(moved.setID == setID)
    }

    @Test func endingNeverBeforeNow() {
        let now = t0.addingTimeInterval(30)
        #expect(timer().ending(at: t0, changedAt: now).endsAt == now)
    }

    @Test func codableRoundTrip() throws {
        let original = timer()
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(RestTimer.self, from: data)
        #expect(decoded == original)
    }
}
