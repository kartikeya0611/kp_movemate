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

    @Test func codableRoundTrip() throws {
        let original = timer()
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(RestTimer.self, from: data)
        #expect(decoded == original)
    }
}
