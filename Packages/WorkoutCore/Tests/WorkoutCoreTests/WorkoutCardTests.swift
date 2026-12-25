import Foundation
import Testing
@testable import WorkoutCore

struct WorkoutCardTests {
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    /// `t0` plus some seconds.
    private func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }

    private func row(
        _ number: Int, type: SetType = .normal, side: Side? = nil,
        values: SetValues = SetValues(weightKg: 50, reps: 10), ticked: Bool = false
    ) -> WorkoutSnapshot.Row {
        WorkoutSnapshot.Row(
            id: UUID(), number: number, setCount: 3, setIndex: number - 1, rowOrder: number - 1,
            type: type, side: side, values: values, completedAt: ticked ? t0 : nil
        )
    }

    private func slot(rows: [WorkoutSnapshot.Row], kind: ExerciseKind = .strength) -> WorkoutSnapshot.Slot {
        WorkoutSnapshot.Slot(
            id: UUID(), exerciseID: UUID(), name: "Lat Pulldown", kind: kind, sortOrder: 0,
            targetSets: 3, repRangeLow: 8, repRangeHigh: 12, restSeconds: 90, notes: "", rows: rows
        )
    }

    private func workout(_ slots: [WorkoutSnapshot.Slot]) -> WorkoutSnapshot.Info {
        WorkoutSnapshot.Info(id: UUID(), title: "Test Day", planDayID: nil, startedAt: t0, exercises: slots)
    }

    private func timer(seconds: Int = 90) -> RestTimer {
        RestTimer(setID: UUID(), startedAt: t0, seconds: seconds, nextLabel: "Set 3 · Lat Pulldown")
    }

    /// The card with no rest, for one exercise with the given rows.
    private func message(_ rows: [WorkoutSnapshot.Row], kind: ExerciseKind = .strength) -> WorkoutCard.Message {
        WorkoutCard(workout: workout([slot(rows: rows, kind: kind)]), rest: nil, now: t0).message
    }

    @Test func restingShowsCountdownAndNextSet() throws {
        let rows = [row(1, ticked: true), row(2, ticked: true), row(3)]
        let card = WorkoutCard(workout: workout([slot(rows: rows)]), rest: timer(), now: at(10))
        #expect(card.message == .next(values: "50 kg × 10", label: "Set 3 · Lat Pulldown"))
        let rest = try #require(card.rest)
        #expect(rest.startedAt == t0)
        #expect(rest.endsAt == at(90))
        #expect(rest.interval == t0...at(90))
    }

    @Test func noRestShowsOnlyTheNextSet() {
        let card = WorkoutCard(workout: workout([slot(rows: [row(1)])]), rest: nil, now: t0)
        #expect(card.message == .next(values: "50 kg × 10", label: "Set 1 · Lat Pulldown"))
        #expect(card.rest == nil)
    }

    @Test(arguments: [90.0, 200.0])
    func finishedRestIsLeftOut(now: TimeInterval) {
        let card = WorkoutCard(workout: workout([slot(rows: [row(1)])]), rest: timer(), now: at(now))
        #expect(card.rest == nil)
    }

    @Test func rightSideAfterLeft() {
        let rows = [row(1, side: .left, ticked: true), row(1, side: .right)]
        #expect(message(rows) == .next(values: "50 kg × 10", label: "Set 1 R · Lat Pulldown"))
    }

    @Test func warmUp() {
        #expect(message([row(1, type: .warmup)]) == .next(values: "50 kg × 10", label: "Warm-up · Lat Pulldown"))
    }

    @Test func bodyweight() {
        let rows = [row(1, values: SetValues(reps: 12))]
        #expect(message(rows) == .next(values: "BW × 12", label: "Set 1 · Lat Pulldown"))
    }

    @Test func missingReps() {
        let rows = [row(1, values: .empty)]
        #expect(message(rows) == .next(values: "BW × –", label: "Set 1 · Lat Pulldown"))
    }

    @Test func cardio() {
        let rows = [row(1, values: SetValues(durationMinutes: 15, speedKmh: 5.5))]
        #expect(message(rows, kind: .cardio) == .next(values: "15 min · 5.5 km/h", label: "Set 1 · Lat Pulldown"))
    }

    @Test func everySetTicked() {
        #expect(message([row(1, ticked: true), row(2, ticked: true)]) == .allDone)
    }

    @Test(arguments: [0, 2])
    func noExercises(emptyExercises: Int) {
        let slots = (0..<emptyExercises).map { _ in slot(rows: []) }
        let card = WorkoutCard(workout: workout(slots), rest: nil, now: t0)
        #expect(card.message == .noExercises(title: "Test Day"))
    }

    @Test func restStillShowsAfterTheLastSet() {
        let card = WorkoutCard(workout: workout([slot(rows: [row(1, ticked: true)])]), rest: timer(), now: at(10))
        #expect(card.message == .allDone)
        #expect(card.rest?.endsAt == at(90))
    }

    @Test func intervalNeverTraps() {
        let rest = WorkoutCard.Rest(startedAt: at(10), endsAt: t0)
        #expect(rest.interval == t0...t0)
    }

    @Test(arguments: [
        WorkoutCard(
            message: .next(values: "50 kg × 10", label: "Set 3 · Lat Pulldown"),
            rest: WorkoutCard.Rest(
                startedAt: Date(timeIntervalSince1970: 1_700_000_000),
                endsAt: Date(timeIntervalSince1970: 1_700_000_090)
            )
        ),
        WorkoutCard(message: .allDone, rest: nil),
        WorkoutCard(message: .noExercises(title: "Test Day"), rest: nil),
    ])
    func roundTripsAsJSON(card: WorkoutCard) throws {
        let data = try JSONEncoder().encode(card)
        #expect(try JSONDecoder().decode(WorkoutCard.self, from: data) == card)
    }

    @Test func linkMatchesItselfButNotAFile() throws {
        #expect(WorkoutCardLink.url.absoluteString == "workout-card://open")
        #expect(WorkoutCardLink.matches(WorkoutCardLink.url))
        let file = try #require(URL(string: "file:///x/plan.json"))
        #expect(!WorkoutCardLink.matches(file))
    }
}
