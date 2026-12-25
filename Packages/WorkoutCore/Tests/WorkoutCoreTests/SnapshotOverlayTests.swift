import Foundation
import Testing
@testable import WorkoutCore

struct SnapshotOverlayTests {
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)
    let workoutID = UUID()

    /// `t0` plus some seconds.
    private func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }

    private func row(_ number: Int, side: Side? = nil, rest: Int? = 90) -> WorkoutSnapshot.Row {
        WorkoutSnapshot.Row(
            id: UUID(), number: number, setCount: 3, setIndex: number - 1, rowOrder: number - 1,
            type: .normal, side: side, values: SetValues(weightKg: 72.5, reps: 10), restAfterTick: rest
        )
    }

    /// One exercise, "A", with the given rows (three plain sets unless told otherwise).
    private func snapshot(rows: [WorkoutSnapshot.Row]? = nil, rest: RestTimer? = nil) -> WorkoutSnapshot {
        let slot = WorkoutSnapshot.Slot(
            id: UUID(), exerciseID: UUID(), name: "A", kind: .strength, sortOrder: 0,
            targetSets: 3, repRangeLow: 8, repRangeHigh: 12, restSeconds: 90, notes: "",
            rows: rows ?? [row(1), row(2), row(3)]
        )
        let info = WorkoutSnapshot.Info(id: workoutID, title: "Test", planDayID: nil, startedAt: t0, exercises: [slot])
        return WorkoutSnapshot(revision: 1, workout: info, rest: rest)
    }

    private func command(_ action: WatchCommand.Action, at date: Date) -> WatchCommand {
        WatchCommand(id: UUID(), workoutID: workoutID, madeAt: date, action: action)
    }

    private func tick(_ setID: UUID, at date: Date, kg: Double = 70, changedAt: Date? = nil) -> WatchCommand {
        command(.tick(setID: setID, values: SetValues(weightKg: kg, reps: 8), valuesChangedAt: changedAt), at: date)
    }

    private func rows(_ snapshot: WorkoutSnapshot) throws -> [WorkoutSnapshot.Row] {
        try #require(snapshot.workout?.exercises.first).rows
    }

    private func firstSetID(_ snapshot: WorkoutSnapshot) throws -> UUID {
        try #require(rows(snapshot).first).id
    }

    /// A phone-owned rest that began at `startedAt` after ticking `setID`.
    private func phoneRest(_ setID: UUID, startedAt: Date) -> RestTimer {
        RestTimer(setID: setID, startedAt: startedAt, seconds: 90, nextLabel: "Set 2 · A")
    }

    @Test func tickMarksTheRowAndStartsAWatchRest() throws {
        let base = snapshot()
        let setID = try firstSetID(base)
        let result = base.overlaying([tick(setID, at: at(5), changedAt: at(4))], now: at(6))

        let ticked = try #require(rows(result).first)
        #expect(ticked.completedAt == at(5))
        #expect(ticked.tickChangedAt == at(5))
        #expect(ticked.values == SetValues(weightKg: 70, reps: 8))
        #expect(ticked.valuesChangedAt == at(4))

        let rest = try #require(result.rest)
        #expect(rest.setID == setID)
        #expect(rest.owner == .watch)
        #expect(rest.startedAt == at(5))
        #expect(rest.changedAt == at(5))
        #expect(rest.endsAt == at(95))
        #expect(rest.nextLabel == "Set 2 · A")
    }

    @Test func lastTickStartsARestWithNothingNext() throws {
        let base = snapshot(rows: [row(1)])
        let result = base.overlaying([tick(try firstSetID(base), at: at(5))], now: at(6))
        #expect(result.rest?.nextLabel == "")
    }

    @Test func tickOnTheLeftSideStartsNoRest() throws {
        // The phone sends no rest length for the left row of a pair.
        let base = snapshot(rows: [row(1, side: .left, rest: nil), row(1, side: .right)])
        let result = base.overlaying([tick(try firstSetID(base), at: at(5))], now: at(6))
        #expect(try rows(result).first?.completedAt == at(5))
        #expect(result.rest == nil)
    }

    @Test func untouchedValuesKeepThePhones() throws {
        let base = snapshot()
        let result = base.overlaying([tick(try firstSetID(base), at: at(5))], now: at(6))
        let ticked = try #require(rows(result).first)
        #expect(ticked.completedAt == at(5))
        #expect(ticked.values.weightKg == 72.5)
        #expect(ticked.valuesChangedAt == nil)
    }

    @Test func newerPhoneEditBeatsAnOlderWatchEdit() throws {
        var base = snapshot()
        base.workout?.exercises[0].rows[0].valuesChangedAt = at(20)
        let edit = command(.edit(setID: try firstSetID(base), values: SetValues(weightKg: 60, reps: 6)), at: at(10))
        #expect(base.overlaying([edit], now: at(30)) == base)
    }

    @Test func newerWatchEditBeatsAnOlderPhoneEdit() throws {
        var base = snapshot()
        base.workout?.exercises[0].rows[0].valuesChangedAt = at(10)
        let edit = command(.edit(setID: try firstSetID(base), values: SetValues(weightKg: 60, reps: 6)), at: at(20))
        let edited = try #require(rows(base.overlaying([edit], now: at(30))).first)
        #expect(edited.values == SetValues(weightKg: 60, reps: 6))
        #expect(edited.valuesChangedAt == at(20))
        #expect(edited.completedAt == nil)
    }

    @Test func commandsApplyInTheOrderTheyWereMade() throws {
        let base = snapshot()
        let setID = try firstSetID(base)
        let first = command(.edit(setID: setID, values: SetValues(weightKg: 60, reps: 6)), at: at(10))
        let second = command(.edit(setID: setID, values: SetValues(weightKg: 65, reps: 5)), at: at(20))
        let result = base.overlaying([second, first], now: at(30))
        #expect(try rows(result).first?.values == SetValues(weightKg: 65, reps: 5))
    }

    @Test(arguments: [(5.0, 10.0), (10.0, 5.0)])
    func tickOnATickedRowKeepsTheEarlierTimeAndStartsNoRest(phone: Double, watch: Double) throws {
        var base = snapshot()
        base.workout?.exercises[0].rows[0].completedAt = at(phone)
        base.workout?.exercises[0].rows[0].tickChangedAt = at(phone)
        let command = tick(try firstSetID(base), at: at(watch), changedAt: at(watch))
        let result = base.overlaying([command], now: at(12))
        let ticked = try #require(rows(result).first)
        #expect(ticked.completedAt == at(5))
        #expect(ticked.tickChangedAt == at(10))
        #expect(ticked.values.weightKg == 70)
        #expect(result.rest == nil)
    }

    @Test func tickOlderThanAPhoneUntickOnlyChangesTheValues() throws {
        var base = snapshot()
        base.workout?.exercises[0].rows[0].tickChangedAt = at(20)
        let command = tick(try firstSetID(base), at: at(10), changedAt: at(9))
        let result = base.overlaying([command], now: at(30))
        let unticked = try #require(rows(result).first)
        #expect(unticked.completedAt == nil)
        #expect(unticked.tickChangedAt == at(20))
        #expect(unticked.values.weightKg == 70)
        #expect(result.rest == nil)
    }

    @Test(arguments: [(nil, "numbers only shown"), (9.0, "numbers turned on the Watch")])
    func tickBringsBackRepsClearedOnThePhone(changedAt: Double?, reason: String) throws {
        var base = snapshot()
        base.workout?.exercises[0].rows[0].values = SetValues(weightKg: 72.5)
        base.workout?.exercises[0].rows[0].valuesChangedAt = at(20)
        let command = tick(try firstSetID(base), at: at(10), changedAt: changedAt.map(at))
        let ticked = try #require(rows(base.overlaying([command], now: at(30))).first)
        #expect(ticked.completedAt == at(10))
        #expect(ticked.values == SetValues(weightKg: 70, reps: 8))
        #expect(ticked.valuesChangedAt == at(10))
    }

    @Test func cardioTickNeedsMinutes() throws {
        var base = snapshot()
        base.workout?.exercises[0].kind = .cardio
        base.workout?.exercises[0].rows[0].values = SetValues(speedKmh: 5)
        let setID = try firstSetID(base)
        let noMinutes = SetValues(reps: 8, speedKmh: 5)
        let blank = command(.tick(setID: setID, values: noMinutes, valuesChangedAt: nil), at: at(5))
        #expect(base.overlaying([blank], now: at(6)) == base)

        let walk = SetValues(durationMinutes: 15, speedKmh: 5.5)
        let full = command(.tick(setID: setID, values: walk, valuesChangedAt: nil), at: at(5))
        let ticked = try #require(rows(base.overlaying([full], now: at(6))).first)
        #expect(ticked.completedAt == at(5))
        #expect(ticked.values == walk)
    }

    @Test func blankTickOnABlankRowChangesNothing() throws {
        var base = snapshot(rest: phoneRest(UUID(), startedAt: t0))
        base.workout?.exercises[0].rows[0].values = .empty
        let blank = command(
            .tick(setID: try firstSetID(base), values: SetValues(weightKg: 70), valuesChangedAt: at(5)), at: at(5)
        )
        #expect(base.overlaying([blank], now: at(6)) == base)
    }

    @Test func alreadyAppliedCommandIsIgnored() throws {
        var base = snapshot()
        let command = tick(try firstSetID(base), at: at(5), changedAt: at(5))
        base.appliedCommandIDs = [command.id]
        #expect(base.overlaying([command], now: at(6)) == base)
    }

    @Test func restEndMovesTheCurrentRest() throws {
        let setID = UUID()
        let base = snapshot(rest: phoneRest(setID, startedAt: t0))
        let result = base.overlaying([command(.setRestEnd(setID: setID, endsAt: at(105)), at: at(10))], now: at(11))
        let rest = try #require(result.rest)
        #expect(rest.endsAt == at(105))
        #expect(rest.changedAt == at(10))
        #expect(rest.owner == .phone)
    }

    @Test func restChangeForAnEarlierRestIsIgnored() {
        let base = snapshot(rest: phoneRest(UUID(), startedAt: t0))
        let earlier = UUID()
        let commands = [
            command(.setRestEnd(setID: earlier, endsAt: at(200)), at: at(10)),
            command(.skipRest(setID: earlier), at: at(11)),
        ]
        #expect(base.overlaying(commands, now: at(12)) == base)
    }

    @Test func olderSkipDoesNotUndoANewerChange() {
        let setID = UUID()
        let changed = phoneRest(setID, startedAt: t0).ending(at: at(120), changedAt: at(20))
        let base = snapshot(rest: changed)
        #expect(base.overlaying([command(.skipRest(setID: setID), at: at(10))], now: at(30)) == base)
    }

    @Test func skipRemovesTheRest() {
        let setID = UUID()
        let base = snapshot(rest: phoneRest(setID, startedAt: t0))
        let result = base.overlaying([command(.skipRest(setID: setID), at: at(10))], now: at(11))
        #expect(result.rest == nil)
    }

    @Test func tickWhoseRestIsOverStartsNone() throws {
        let base = snapshot()
        let result = base.overlaying([tick(try firstSetID(base), at: t0)], now: at(300))
        #expect(try rows(result).first?.completedAt == t0)
        #expect(result.rest == nil)
    }

    @Test func olderTickKeepsANewerRest() throws {
        let newer = phoneRest(UUID(), startedAt: at(20))
        let base = snapshot(rest: newer)
        let result = base.overlaying([tick(try firstSetID(base), at: at(10))], now: at(30))
        #expect(try rows(result).first?.completedAt == at(10))
        #expect(result.rest == newer)
    }

    @Test(arguments: [(95.0, true), (110.0, false)])
    func extendedRestIsJudgedByItsNewEnd(now: Double, isRunning: Bool) throws {
        let base = snapshot()
        let setID = try firstSetID(base)
        let commands = [
            tick(setID, at: t0),
            command(.setRestEnd(setID: setID, endsAt: at(105)), at: at(80)),
        ]
        let result = base.overlaying(commands, now: at(now))
        #expect(result.rest?.endsAt == (isRunning ? at(105) : nil))
    }

    @Test func tickThenSkipLeavesNoRest() throws {
        let base = snapshot()
        let setID = try firstSetID(base)
        let commands = [tick(setID, at: at(5)), command(.skipRest(setID: setID), at: at(10))]
        #expect(base.overlaying(commands, now: at(11)).rest == nil)
    }

    @Test func newerTickReplacesAnOlderRunningRest() throws {
        let base = snapshot(rest: phoneRest(UUID(), startedAt: t0))
        let setID = try firstSetID(base)
        let result = base.overlaying([tick(setID, at: at(10))], now: at(20))
        #expect(result.rest?.setID == setID)
        #expect(result.rest?.endsAt == at(100))
    }

    @Test func newerTickWhoseRestIsOverAlsoEndsAnOlderLongerRest() throws {
        let longer = RestTimer(setID: UUID(), startedAt: t0, seconds: 600, nextLabel: "Set 2 · A")
        let base = snapshot(rest: longer)
        let result = base.overlaying([tick(try firstSetID(base), at: at(10))], now: at(200))
        #expect(result.rest == nil)
    }

    @Test func unknownSetOrWorkoutChangesNothing() throws {
        let setID = UUID()
        let base = snapshot(rest: phoneRest(setID, startedAt: t0))
        let unknownSet = tick(UUID(), at: at(5), changedAt: at(5))
        let otherWorkout = WatchCommand(
            id: UUID(), workoutID: UUID(), madeAt: at(5), action: .skipRest(setID: setID)
        )
        #expect(base.overlaying([unknownSet, otherWorkout], now: at(6)) == base)

        let empty = WorkoutSnapshot(revision: 2)
        #expect(empty.overlaying([unknownSet], now: at(6)) == empty)
    }

    @Test(arguments: [
        WatchCommand.Action.tick(setID: UUID(), values: SetValues(weightKg: 70, reps: 8), valuesChangedAt: nil),
        .edit(setID: UUID(), values: SetValues(durationMinutes: 15, speedKmh: 5.5, inclinePercent: 10)),
        .setRestEnd(setID: UUID(), endsAt: Date(timeIntervalSince1970: 1_700_000_090)),
        .skipRest(setID: UUID()),
    ])
    func commandsRoundTripThroughJSON(action: WatchCommand.Action) throws {
        let original = command(action, at: t0)
        let data = try JSONEncoder().encode(original)
        #expect(try JSONDecoder().decode(WatchCommand.self, from: data) == original)
    }
}
