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
        WorkoutCard(workout: workout([slot(rows: rows, kind: kind)]), rest: nil, cardio: nil, now: t0).message
    }

    @Test func restingShowsCountdownAndNextSet() throws {
        let rows = [row(1, ticked: true), row(2, ticked: true), row(3)]
        let card = WorkoutCard(workout: workout([slot(rows: rows)]), rest: timer(), cardio: nil, now: at(10))
        #expect(card.message == .next(values: "50 kg × 10", label: "Set 3 · Lat Pulldown"))
        let rest = try #require(card.rest)
        #expect(rest.startedAt == t0)
        #expect(rest.endsAt == at(90))
        #expect(rest.interval == t0...at(90))
    }

    @Test func noRestShowsOnlyTheNextSet() {
        let card = WorkoutCard(workout: workout([slot(rows: [row(1)])]), rest: nil, cardio: nil, now: t0)
        #expect(card.message == .next(values: "50 kg × 10", label: "Set 1 · Lat Pulldown"))
        #expect(card.rest == nil)
    }

    @Test(arguments: [90.0, 200.0])
    func finishedRestIsLeftOut(now: TimeInterval) {
        let card = WorkoutCard(workout: workout([slot(rows: [row(1)])]), rest: timer(), cardio: nil, now: at(now))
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
        let card = WorkoutCard(workout: workout(slots), rest: nil, cardio: nil, now: t0)
        #expect(card.message == .noExercises(title: "Test Day"))
    }

    @Test func restStillShowsAfterTheLastSet() {
        let card = WorkoutCard(workout: workout([slot(rows: [row(1, ticked: true)])]), rest: timer(), cardio: nil, now: at(10))
        #expect(card.message == .allDone)
        #expect(card.rest?.endsAt == at(90))
    }

    // MARK: - Rest over

    private let nextUp = WorkoutCard.Message.next(values: "50 kg × 10", label: "Set 3 · Lat Pulldown")

    /// A 90 s rest after `set`, from `t0`.
    private func rest(after set: WorkoutSnapshot.Row, startedAt: Date? = nil) -> RestTimer {
        RestTimer(setID: set.id, startedAt: startedAt ?? t0, seconds: 90, nextLabel: "Set 3 · Lat Pulldown")
    }

    private func card(
        _ slots: [WorkoutSnapshot.Slot], rest: RestTimer? = nil, cardio: CardioCountdown? = nil, at seconds: TimeInterval
    ) -> WorkoutCard {
        WorkoutCard(workout: workout(slots), rest: rest, cardio: cardio, now: at(seconds))
    }

    @Test func restOver() {
        let rows = [row(1, ticked: true), row(2, ticked: true), row(3)]
        let card = card([slot(rows: rows)], rest: rest(after: rows[1]), at: 90)
        #expect(card == WorkoutCard(message: nextUp, rest: nil, heading: "Rest over"))
        #expect(!card.canSkip)
    }

    @Test func runningRestCanBeSkipped() {
        let rows = [row(1, ticked: true), row(2)]
        let card = card([slot(rows: rows)], rest: rest(after: rows[0]), at: 10)
        #expect(card.canSkip)
        #expect(card.isCardio == nil)
        #expect(card.heading == nil)
    }

    @Test func noRestOverOnceItsSetIsUnticked() {
        let rows = [row(1, ticked: true), row(2), row(3)]
        let card = card([slot(rows: rows)], rest: rest(after: rows[1]), at: 100)
        #expect(card.heading == nil)
    }

    /// The drop set has no rest after it, so the older rest's end is no longer news.
    @Test func noRestOverAfterALaterTick() {
        var drop = row(3, type: .drop, ticked: true)
        drop.completedAt = at(95)
        let rows = [row(1, ticked: true), row(2, ticked: true), drop, row(4)]
        let card = card([slot(rows: rows)], rest: rest(after: rows[1]), at: 100)
        #expect(card.heading == nil)
    }

    /// A left side or a drop set ticked mid-rest starts no new rest, so the old one runs on and its end is news:
    /// on the card scheduled for the end, and on the one shown later.
    @Test(arguments: [90.0, 100.0])
    func restOverAfterATickDuringTheRest(now: TimeInterval) {
        var left = row(3, side: .left, ticked: true)
        left.completedAt = at(60)
        let rows = [row(1, ticked: true), row(2, ticked: true), left, row(3, side: .right)]
        let card = card([slot(rows: rows)], rest: rest(after: rows[1]), at: now)
        #expect(card.heading == "Rest over")
    }

    @Test func restOverWithAllSetsDone() {
        let rows = [row(1, ticked: true)]
        let card = card([slot(rows: rows)], rest: rest(after: rows[0]), at: 100)
        #expect(card == WorkoutCard(message: .allDone, rest: nil, heading: "Rest over"))
    }

    // MARK: - Cardio

    private func walkRow(speed: Double? = 5.5, incline: Double? = 2, ticked: Bool = false) -> WorkoutSnapshot.Row {
        row(1, values: SetValues(durationMinutes: 15, speedKmh: speed, inclinePercent: incline), ticked: ticked)
    }

    /// A 15 min walk of `row`, from `t0`.
    private func walk(_ row: WorkoutSnapshot.Row, name: String = "Treadmill Walk") -> CardioCountdown {
        CardioCountdown(setID: row.id, startedAt: t0, minutes: 15, exerciseName: name)
    }

    @Test func walking() {
        let row = walkRow()
        let card = card([slot(rows: [row], kind: .cardio)], cardio: walk(row), at: 10)
        #expect(card == WorkoutCard(
            message: .next(values: "Treadmill Walk", label: "15 min · 5.5 km/h · 2%"),
            rest: WorkoutCard.Rest(startedAt: t0, endsAt: at(900)), isCardio: true
        ))
        #expect(!card.canSkip)
    }

    @Test func walkingWithoutSpeedAndIncline() {
        let row = walkRow(speed: nil, incline: nil)
        let card = card([slot(rows: [row], kind: .cardio)], cardio: walk(row), at: 10)
        #expect(card.message == .next(values: "Treadmill Walk", label: "15 min"))
    }

    @Test(arguments: [("Treadmill Walk", "Walk done"), ("Bike", "Cardio done")])
    func cardioDone(name: String, heading: String) {
        let row = walkRow()
        let card = card([slot(rows: [row], kind: .cardio)], cardio: walk(row, name: name), at: 900)
        #expect(card == WorkoutCard(
            message: .next(values: "15 min", label: name), rest: nil, isCardio: true, heading: heading
        ))
    }

    @Test func noWalkDoneOnceTheRowIsTicked() {
        let row = walkRow(ticked: true)
        let card = card([slot(rows: [row], kind: .cardio)], cardio: walk(row), at: 1000)
        #expect(card == WorkoutCard(message: .allDone, rest: nil))
    }

    @Test func noWalkDoneOnceTheRowIsGone() {
        let card = card([slot(rows: [row(1)])], cardio: walk(walkRow()), at: 1000)
        #expect(card.heading == nil)
    }

    @Test func aRestThatEndedLaterThanTheWalkWins() {
        let set = row(1, ticked: true)
        let walking = walkRow()
        let slots = [slot(rows: [set, row(2)]), slot(rows: [walking], kind: .cardio)]
        let card = card(slots, rest: rest(after: set, startedAt: at(1000)), cardio: walk(walking), at: 1100)
        #expect(card.heading == "Rest over")
    }

    @Test func aWalkThatEndedLaterThanTheRestWins() {
        let set = row(1, ticked: true)
        let walking = walkRow()
        let slots = [slot(rows: [set, row(2)]), slot(rows: [walking], kind: .cardio)]
        let card = card(slots, rest: rest(after: set), cardio: walk(walking), at: 1100)
        #expect(card.heading == "Walk done")
    }

    @Test func aRunningWalkWinsOverARunningRest() {
        let set = row(1, ticked: true)
        let walking = walkRow()
        let slots = [slot(rows: [set, row(2)]), slot(rows: [walking], kind: .cardio)]
        let card = card(slots, rest: rest(after: set), cardio: walk(walking), at: 10)
        #expect(card.isCardio == true)
        #expect(card.rest?.endsAt == at(900))
    }

    @Test func aRunningRestWinsOverAFinishedWalk() {
        let set = row(1, ticked: true)
        let walking = walkRow()
        let slots = [slot(rows: [set, row(2)]), slot(rows: [walking], kind: .cardio)]
        let card = card(slots, rest: rest(after: set, startedAt: at(1000)), cardio: walk(walking), at: 1010)
        #expect(card.heading == nil)
        #expect(card.rest?.endsAt == at(1090))
    }

    // MARK: - As data

    /// A card still on the Lock Screen after an update of the app has only the old two fields.
    @Test func readsACardMadeByTheOldVersion() throws {
        struct OldCard: Encodable {
            let message: WorkoutCard.Message
            let rest: WorkoutCard.Rest?
        }
        let rest = WorkoutCard.Rest(startedAt: t0, endsAt: at(90))
        let data = try JSONEncoder().encode(OldCard(message: .allDone, rest: rest))
        let card = try JSONDecoder().decode(WorkoutCard.self, from: data)
        #expect(card == WorkoutCard(message: .allDone, rest: rest))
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
        WorkoutCard(message: .allDone, rest: nil, isCardio: true, heading: "Walk done"),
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
