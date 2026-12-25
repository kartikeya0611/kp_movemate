import Foundation
import Testing
@testable import WorkoutCore

@MainActor
final class WatchStoreTests {
    private let t0 = Date(timeIntervalSince1970: 1_700_000_000)
    private let workoutID = UUID()
    private let setIDs = [UUID(), UUID(), UUID()]
    private let folder = FileManager.default.temporaryDirectory.appending(path: "WatchStoreTests-\(UUID().uuidString)")
    private let sender = FakeSender()
    private let alerts = FakeAlerts()
    private let store: WatchStore

    init() {
        store = WatchStore(fileURL: folder.appending(path: "watch.json"), sender: sender, alerts: alerts)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    // MARK: - Helpers

    /// `t0` plus some seconds.
    private func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }

    /// A store opened on the same file, as after a relaunch.
    private func reopenedStore() -> WatchStore {
        WatchStore(fileURL: folder.appending(path: "watch.json"), sender: sender, alerts: alerts)
    }

    /// One exercise with three sets, the first `ticked` of them done. Ticking starts 90 s of rest.
    private func snapshot(
        revision: Int = 1, ticked: Int = 1, values: SetValues = SetValues(weightKg: 70, reps: 10),
        valuesChangedAt: Date? = nil, kind: ExerciseKind = .strength, repRangeLow: Int? = 6,
        rest: RestTimer? = nil, applied: [UUID] = []
    ) -> WorkoutSnapshot {
        let rows = setIDs.enumerated().map { index, id in
            WorkoutSnapshot.Row(
                id: id, number: index + 1, setCount: 3, setIndex: index, rowOrder: index, type: .normal, side: nil,
                values: values, completedAt: index < ticked ? at(-200) : nil, restAfterTick: 90,
                valuesChangedAt: valuesChangedAt
            )
        }
        let slot = WorkoutSnapshot.Slot(
            id: UUID(), exerciseID: UUID(), name: "A", kind: kind, sortOrder: 0, targetSets: 3,
            repRangeLow: repRangeLow, repRangeHigh: 12, restSeconds: 90, notes: "", rows: rows
        )
        let info = WorkoutSnapshot.Info(
            id: workoutID, title: "Test", planDayID: nil, startedAt: at(-300), exercises: [slot]
        )
        return WorkoutSnapshot(revision: revision, workout: info, rest: rest, appliedCommandIDs: applied)
    }

    /// The rest after ticking the first set on the phone, from `t0` to 90 s later.
    private var phoneRest: RestTimer {
        RestTimer(setID: setIDs[0], startedAt: t0, seconds: 90, nextLabel: "Set 2 · A")
    }

    /// The numbers on the set screen.
    private func shownValues(at date: Date) throws -> SetValues {
        guard case let .set(current, _) = store.screen(at: date) else {
            throw UnexpectedScreen()
        }
        return current.row.values
    }

    private func shownRest(at date: Date) throws -> RestTimer {
        guard case let .rest(rest, _) = store.screen(at: date) else {
            throw UnexpectedScreen()
        }
        return rest
    }

    private struct UnexpectedScreen: Error {}

    // MARK: - Screens

    @Test func screensOutsideAWorkoutAndWhenDone() {
        #expect(store.screen(at: t0) == .noWorkout)
        #expect(store.canTick == false)
        store.receive(snapshot(ticked: 3), now: t0)
        #expect(store.screen(at: t0) == .allDone)
        #expect(store.canTick == false)
        store.receive(WorkoutSnapshot(revision: 2), now: t0)
        #expect(store.screen(at: t0) == .noWorkout)
    }

    @Test func setScreenShowsTheCurrentAndNextSet() throws {
        store.receive(snapshot(), now: t0)
        guard case let .set(current, next) = store.screen(at: t0) else { throw UnexpectedScreen() }
        #expect(current.row.id == setIDs[1])
        #expect(next?.row.id == setIDs[2])
    }

    // MARK: - Ticking

    @Test func tickShowsRestAtOnceAndSchedulesTheBuzz() throws {
        store.receive(snapshot(), now: t0)
        store.tickCurrentSet(now: at(5))

        guard case let .rest(rest, next) = store.screen(at: at(5)) else { throw UnexpectedScreen() }
        #expect(rest.owner == .watch)
        #expect(rest.endsAt == at(95))
        #expect(next?.row.id == setIDs[2])
        #expect(alerts.calls == [.schedule(at(95), "next: Set 3 · A")])

        let command = try #require(sender.lastSent.first)
        #expect(sender.batches.count == 1)
        #expect(sender.lastSent.count == 1)
        #expect(command.workoutID == workoutID)
        #expect(command.madeAt == at(5))
        #expect(command.action == .tick(
            setID: setIDs[1], values: SetValues(weightKg: 70, reps: 10), valuesChangedAt: nil
        ))
    }

    @Test func confirmedTickLeavesTheQueue() throws {
        store.receive(snapshot(), now: t0)
        store.tickCurrentSet(now: at(5))
        let command = try #require(sender.lastSent.first)

        // A snapshot made before the phone heard of the tick changes nothing.
        store.receive(snapshot(revision: 2), now: at(6))
        #expect(store.unsent == [command])
        #expect(try shownRest(at: at(6)).setID == setIDs[1])

        let rest = RestTimer(setID: setIDs[1], startedAt: at(5), seconds: 90, nextLabel: "Set 3 · A", owner: .watch)
        store.receive(snapshot(revision: 3, ticked: 2, rest: rest, applied: [command.id]), now: at(7))
        #expect(store.unsent.isEmpty)
        #expect(try shownRest(at: at(7)) == rest)
        #expect(alerts.calls == [.schedule(at(95), "next: Set 3 · A")], "still scheduled, and only once")
    }

    @Test func tickDuringARestOrWithNothingLeftDoesNothing() {
        store.tickCurrentSet(now: t0)
        store.receive(snapshot(), now: t0)
        store.tickCurrentSet(now: at(5))
        store.tickCurrentSet(now: at(20))
        #expect(store.unsent.count == 1)

        store.receive(snapshot(revision: 2, ticked: 3), now: at(200))
        store.tickCurrentSet(now: at(201))
        #expect(sender.batches.count == 1)
    }

    /// The second set is the left side of a pair, so ticking it starts no rest and shows the right side at once.
    @Test func quickSecondTapAfterALeftSideDoesNothing() throws {
        var pair = snapshot()
        pair.workout?.exercises[0].rows[1].side = .left
        pair.workout?.exercises[0].rows[1].restAfterTick = nil
        pair.workout?.exercises[0].rows[2].side = .right
        store.receive(pair, now: t0)

        store.tick(setIDs[1], now: at(5))
        store.tick(setIDs[2], now: at(5.9))
        #expect(store.unsent.count == 1)
        store.tick(setIDs[2], now: at(6))
        #expect(store.unsent.map(\.madeAt) == [at(5), at(6)])
    }

    @Test func tickOfASetNoLongerShownDoesNothing() {
        store.receive(snapshot(), now: t0)
        store.tick(setIDs[0], now: at(1))
        store.tick(setIDs[2], now: at(3))
        #expect(sender.batches.isEmpty)
    }

    @Test func turnForASetNoLongerShownDoesNothing() throws {
        store.receive(snapshot(), now: t0)
        store.turn(.weight, steps: 1, for: setIDs[0], now: at(1))
        store.turn(.weight, steps: 1, for: setIDs[2], now: at(2))
        #expect(try shownValues(at: at(2)).weightKg == 70)
        #expect(store.lastUnsentEditAt == nil)
    }

    @Test func lastRestHasNoNextSet() throws {
        store.receive(snapshot(ticked: 2), now: t0)
        store.tickCurrentSet(now: at(5))
        guard case let .rest(_, next) = store.screen(at: at(5)) else { throw UnexpectedScreen() }
        #expect(next == nil)
        #expect(alerts.calls == [.schedule(at(95), "Rest over")])
        #expect(store.screen(at: at(95)) == .allDone)
    }

    // MARK: - Snapshots

    @Test func oldSnapshotIsIgnored() throws {
        store.receive(snapshot(revision: 5, values: SetValues(weightKg: 80, reps: 5)), now: t0)
        store.receive(snapshot(revision: 4), now: at(1))
        #expect(try shownValues(at: at(1)).weightKg == 80)
    }

    @Test func snapshotOfAnUnknownVersionIsIgnored() throws {
        store.receive(snapshot(), now: t0)
        var newer = snapshot(revision: 2, values: SetValues(weightKg: 80, reps: 5))
        newer.version = WorkoutSnapshot.currentVersion + 1
        store.receive(newer, now: at(1))
        #expect(try shownValues(at: at(1)).weightKg == 70)
    }

    // MARK: - Turning the Crown

    @Test(arguments: [(6, 6), (nil, 8)])
    func blankSetNeedsReps(repRangeLow: Int?, firstReps: Int) throws {
        store.receive(snapshot(values: .empty, repRangeLow: repRangeLow), now: t0)
        #expect(store.canTick == false)
        store.tickCurrentSet(now: at(1))
        #expect(sender.batches.isEmpty)

        store.turnCurrentSet(.reps, steps: 1, now: at(2))
        #expect(try shownValues(at: at(2)).reps == firstReps)
        #expect(store.canTick)
        store.tickCurrentSet(now: at(3))
        #expect(sender.lastSent.map(\.action) == [
            .tick(setID: setIDs[1], values: SetValues(reps: firstReps), valuesChangedAt: at(2)),
        ])
    }

    @Test func weightStepsToBodyweightAndBack() throws {
        store.receive(snapshot(values: SetValues(weightKg: 0.5, reps: 10)), now: t0)
        store.turnCurrentSet(.weight, steps: -1, now: at(1))
        #expect(try shownValues(at: at(1)).weightKg == 0)
        store.turnCurrentSet(.weight, steps: -1, now: at(2))
        #expect(try shownValues(at: at(2)).weightKg == nil)
        store.turnCurrentSet(.weight, steps: -1, now: at(3))
        #expect(try shownValues(at: at(3)).weightKg == nil)
        store.turnCurrentSet(.weight, steps: 1, now: at(4))
        #expect(try shownValues(at: at(4)).weightKg == 0)
        store.turnCurrentSet(.weight, steps: 3, now: at(5))
        #expect(try shownValues(at: at(5)).weightKg == 1.5)
    }

    @Test(arguments: [(63.6, 1, 64.1), (17.1, -3, 15.6)])
    func weightStaysExactThereAndBack(start: Double, steps: Int, turned: Double) throws {
        store.receive(snapshot(values: SetValues(weightKg: start, reps: 10)), now: t0)
        store.turnCurrentSet(.weight, steps: steps, now: at(1))
        #expect(try shownValues(at: at(1)).weightKg == turned)
        store.turnCurrentSet(.weight, steps: -steps, now: at(2))
        #expect(try shownValues(at: at(2)).weightKg == start)
    }

    @Test(arguments: [
        (ValueField.weight, 2, 500.0), (.reps, 5, 100.0), (.reps, -200, 0.0),
    ])
    func strengthStaysInsideTheLimits(field: ValueField, steps: Int, expected: Double) throws {
        store.receive(snapshot(values: SetValues(weightKg: 499.5, reps: 98)), now: t0)
        store.turnCurrentSet(field, steps: steps, now: at(1))
        let values = try shownValues(at: at(1))
        #expect((field == .weight ? values.weightKg : values.reps.map(Double.init)) == expected)
    }

    @Test(arguments: [
        (ValueField.minutes, 2, SetValues(durationMinutes: 17, speedKmh: 5.5, inclinePercent: 1)),
        (.speed, 3, SetValues(durationMinutes: 15, speedKmh: 5.8, inclinePercent: 1)),
        (.incline, -1, SetValues(durationMinutes: 15, speedKmh: 5.5, inclinePercent: 0.5)),
        (.incline, -5, SetValues(durationMinutes: 15, speedKmh: 5.5, inclinePercent: 0)),
    ])
    func cardioSteps(field: ValueField, steps: Int, expected: SetValues) throws {
        let start = SetValues(durationMinutes: 15, speedKmh: 5.5, inclinePercent: 1)
        store.receive(snapshot(values: start, kind: .cardio), now: t0)
        // One step at a time, as the Crown does, so rounding errors would add up.
        for step in 1...abs(steps) {
            store.turnCurrentSet(field, steps: steps.signum(), now: at(Double(step)))
        }
        #expect(try shownValues(at: at(10)) == expected)
    }

    @Test func blankCardioStartsFromZero() throws {
        store.receive(snapshot(values: .empty, kind: .cardio), now: t0)
        store.turnCurrentSet(.minutes, steps: -1, now: at(1))
        #expect(store.canTick == false)
        store.turnCurrentSet(.minutes, steps: 1, now: at(2))
        #expect(try shownValues(at: at(2)).durationMinutes == 1)
        #expect(store.canTick)
    }

    @Test(arguments: [(ValueField.minutes, 12.5, 13.5), (.speed, 5.55, 5.65), (.incline, 1.2, 1.7)])
    func cardioBetweenStepsMovesByOneStep(field: ValueField, start: Double, up: Double) throws {
        let values = SetValues(durationMinutes: start, speedKmh: start, inclinePercent: start)
        store.receive(snapshot(values: values, kind: .cardio), now: t0)
        func shown(at date: Date) throws -> Double? {
            let values = try shownValues(at: date)
            return switch field {
            case .minutes: values.durationMinutes
            case .speed: values.speedKmh
            default: values.inclinePercent
            }
        }
        store.turnCurrentSet(field, steps: 1, now: at(1))
        #expect(try shown(at: at(1)) == up)
        store.turnCurrentSet(field, steps: -1, now: at(2))
        #expect(try shown(at: at(2)) == start)
    }

    @Test func numbersAboveTheLimitOnlyTurnDown() throws {
        store.receive(snapshot(values: SetValues(weightKg: 510, reps: 120)), now: t0)
        store.turnCurrentSet(.weight, steps: 1, now: at(1))
        store.turnCurrentSet(.reps, steps: 1, now: at(2))
        #expect(try shownValues(at: at(2)) == SetValues(weightKg: 510, reps: 120))
        store.turnCurrentSet(.weight, steps: -1, now: at(3))
        store.turnCurrentSet(.reps, steps: -1, now: at(4))
        #expect(try shownValues(at: at(4)) == SetValues(weightKg: 509.5, reps: 119))
    }

    @Test func turningIsSentOnceAfterFlush() {
        store.receive(snapshot(), now: t0)
        for step in 1...5 {
            store.turnCurrentSet(.weight, steps: 1, now: at(Double(step)))
        }
        #expect(sender.batches.isEmpty)
        store.flushEdits(now: at(6))
        store.flushEdits(now: at(7))
        #expect(sender.batches.count == 1)
        #expect(sender.lastSent.map(\.action) == [
            .edit(setID: setIDs[1], values: SetValues(weightKg: 72.5, reps: 10)),
        ])
        #expect(sender.lastSent.first?.madeAt == at(5))
    }

    @Test func newEditReplacesTheQueuedOne() {
        store.receive(snapshot(), now: t0)
        store.turnCurrentSet(.weight, steps: 1, now: at(1))
        store.flushEdits(now: at(2))
        store.turnCurrentSet(.reps, steps: 1, now: at(3))
        store.flushEdits(now: at(4))
        #expect(store.unsent.map(\.action) == [
            .edit(setID: setIDs[1], values: SetValues(weightKg: 70.5, reps: 11)),
        ])
    }

    @Test func turnAtTheLimitIsNotAnEdit() {
        store.receive(snapshot(values: SetValues(weightKg: 500, reps: 10)), now: t0)
        store.turnCurrentSet(.weight, steps: 1, now: at(1))
        store.flushEdits(now: at(2))
        #expect(sender.batches.isEmpty)
    }

    @Test(arguments: [true, false])
    func tickCarriesUnflushedEdits(isFlushed: Bool) throws {
        store.receive(snapshot(), now: t0)
        store.turnCurrentSet(.weight, steps: 1, now: at(1))
        store.turnCurrentSet(.weight, steps: 1, now: at(2))
        if isFlushed { store.flushEdits(now: at(3)) }
        store.tickCurrentSet(now: at(4))
        #expect(sender.lastSent.last?.action == .tick(
            setID: setIDs[1], values: SetValues(weightKg: 71, reps: 10), valuesChangedAt: at(2)
        ))
        // An unflushed edit travels with the tick only.
        #expect(sender.lastSent.count == (isFlushed ? 2 : 1))
    }

    @Test(arguments: [(1.0, 70.5), (9.0, 65.0)])
    func newerNumbersWinOverAnUnflushedEdit(phoneChangedAt: Double, shownKg: Double) throws {
        store.receive(snapshot(), now: t0)
        store.turnCurrentSet(.weight, steps: 1, now: at(5))
        let phoneValues = SetValues(weightKg: 65, reps: 10)
        store.receive(snapshot(revision: 2, values: phoneValues, valuesChangedAt: at(phoneChangedAt)), now: at(10))
        #expect(try shownValues(at: at(10)).weightKg == shownKg)

        store.tickCurrentSet(now: at(11))
        let changedAt: Date? = phoneChangedAt < 5 ? at(5) : nil
        #expect(sender.lastSent.map(\.action) == [
            .tick(setID: setIDs[1], values: SetValues(weightKg: shownKg, reps: 10), valuesChangedAt: changedAt),
        ])
    }

    @Test func editStaysWithTheSetItWasMadeOn() throws {
        store.receive(snapshot(), now: t0)
        store.turnCurrentSet(.weight, steps: 1, now: at(1))
        // The phone ticks that set before the edit is sent.
        store.receive(snapshot(revision: 2, ticked: 2), now: at(2))
        #expect(try shownValues(at: at(2)).weightKg == 70)
        store.turnCurrentSet(.reps, steps: 1, now: at(3))
        store.flushEdits(now: at(4))
        #expect(sender.lastSent.map(\.action) == [
            .edit(setID: setIDs[1], values: SetValues(weightKg: 70.5, reps: 10)),
            .edit(setID: setIDs[2], values: SetValues(weightKg: 70, reps: 11)),
        ])
    }

    // MARK: - Changing the rest

    @Test func restChangesAreSentOnceAfterFlush() throws {
        store.receive(snapshot(rest: phoneRest), now: t0)
        store.changeRest(by: 15, now: at(10))
        store.changeRest(by: 5, now: at(11))
        #expect(try shownRest(at: at(11)).endsAt == at(110))
        #expect(sender.batches.isEmpty)

        store.receive(snapshot(revision: 2, rest: phoneRest), now: at(11.5))
        #expect(try shownRest(at: at(11.5)).endsAt == at(110), "survives an incoming snapshot")

        store.flushEdits(now: at(12))
        #expect(sender.lastSent.map(\.action) == [.setRestEnd(setID: setIDs[0], endsAt: at(110))])
        #expect(alerts.calls.isEmpty, "the phone owns this rest")

        store.changeRest(by: -15, now: at(20))
        store.flushEdits(now: at(21))
        #expect(store.unsent.map(\.action) == [.setRestEnd(setID: setIDs[0], endsAt: at(95))])
    }

    @Test func restNeverEndsBeforeNow() throws {
        store.receive(snapshot(rest: phoneRest), now: t0)
        store.changeRest(by: -15, now: at(80))
        #expect(try shownValues(at: at(80)).reps == 10, "back on the set screen")
        store.flushEdits(now: at(81))
        #expect(sender.lastSent.map(\.action) == [.setRestEnd(setID: setIDs[0], endsAt: at(80))])
    }

    @Test func changingAWatchRestMovesTheBuzz() {
        store.receive(snapshot(), now: t0)
        store.tickCurrentSet(now: at(5))
        store.changeRest(by: 15, now: at(10))
        #expect(alerts.calls.last == .schedule(at(110), "next: Set 3 · A"))
    }

    @Test func skipEndsTheRestAndItsBuzz() throws {
        store.receive(snapshot(), now: t0)
        store.tickCurrentSet(now: at(5))
        store.changeRest(by: 15, now: at(10))
        store.skipRest(now: at(11))
        #expect(try shownValues(at: at(11)).reps == 10)
        #expect(alerts.calls.last == .cancel)
        #expect(sender.lastSent.last?.action == .skipRest(setID: setIDs[1]))
        #expect(sender.lastSent.count == 2, "the unsent time change is pointless now")
    }

    @Test func restChangesWithoutARestDoNothing() {
        store.receive(snapshot(), now: t0)
        store.changeRest(by: 15, now: at(1))
        store.skipRest(now: at(2))
        store.flushEdits(now: at(3))
        #expect(sender.batches.isEmpty)
    }

    // MARK: - Time added just before the end

    /// The phone's rest has run out, so its snapshot has none, but the Watch added time first.
    @Test(arguments: [true, false], [true, false])
    func addedTimeOutlivesThePhonesRest(isTickConfirmedFirst: Bool, isRelaunched: Bool) throws {
        store.receive(snapshot(), now: t0)
        store.tick(setIDs[1], now: at(5))
        let applied = sender.lastSent.map(\.id)
        if isTickConfirmedFirst {
            let rest = RestTimer(setID: setIDs[1], startedAt: at(5), seconds: 90, nextLabel: "Set 3 · A", owner: .watch)
            store.receive(snapshot(revision: 2, ticked: 2, rest: rest, applied: applied), now: at(6))
        }
        store.changeRest(by: 15, now: at(94.5))
        store.receive(snapshot(revision: 3, ticked: 2, applied: applied), now: at(95.2))

        let current = isRelaunched ? reopenedStore() : store
        // Another one, still without the added time.
        current.receive(snapshot(revision: 4, ticked: 2, applied: applied), now: at(96))
        guard case let .rest(rest, _) = current.screen(at: at(96)) else { throw UnexpectedScreen() }
        #expect(rest.endsAt == at(110))
        #expect(alerts.calls == [
            .schedule(at(95), "next: Set 3 · A"), .schedule(at(110), "next: Set 3 · A"),
        ])
    }

    @Test func timeAddedOfflineOutlivesThePhonesRest() throws {
        store.receive(snapshot(rest: phoneRest), now: t0)
        sender.isPhoneReachable = false
        store.phoneReachabilityChanged(now: at(10))
        store.changeRest(by: 15, now: at(80))
        store.flushEdits(now: at(81))
        store.receive(snapshot(revision: 2), now: at(92))
        #expect(try shownRest(at: at(92)).endsAt == at(105))
        #expect(alerts.calls.last == .schedule(at(105), "next: Set 2 · A"))
    }

    @Test func skipOnThePhoneBeatsAddedTime() throws {
        store.receive(snapshot(), now: t0)
        store.tick(setIDs[1], now: at(5))
        let applied = sender.lastSent.map(\.id)
        store.changeRest(by: 15, now: at(50))
        store.receive(snapshot(revision: 2, ticked: 2, applied: applied), now: at(60))
        #expect(try shownValues(at: at(60)).reps == 10)
        #expect(alerts.calls.last == .cancel)
    }

    @Test func skipOnThePhoneEndsConfirmedAddedTime() throws {
        store.receive(snapshot(), now: t0)
        store.tick(setIDs[1], now: at(5))
        store.changeRest(by: 15, now: at(50))
        store.flushEdits(now: at(51))
        // Past the first end, but before the one the phone knows of.
        store.receive(snapshot(revision: 2, ticked: 2, applied: sender.lastSent.map(\.id)), now: at(100))
        #expect(try shownValues(at: at(100)).reps == 10)
        #expect(alerts.calls.last == .cancel)
    }

    // MARK: - Alerts

    @Test func skipOnThePhoneCancelsTheBuzz() throws {
        store.receive(snapshot(), now: t0)
        store.tickCurrentSet(now: at(5))
        let command = try #require(sender.lastSent.first)
        store.receive(snapshot(revision: 2, ticked: 2, applied: [command.id]), now: at(20))
        #expect(alerts.calls.last == .cancel)
    }

    @Test func skipOnThePhoneCancelsTheBuzzAfterARelaunch() throws {
        store.receive(snapshot(), now: t0)
        store.tickCurrentSet(now: at(5))
        let command = try #require(sender.lastSent.first)
        let reopened = reopenedStore()
        reopened.receive(snapshot(revision: 2, ticked: 2, applied: [command.id]), now: at(20))
        #expect(alerts.calls.last == .cancel)
    }

    @Test func buzzThatIsDueIsNotCancelled() {
        store.receive(snapshot(), now: t0)
        store.tickCurrentSet(now: at(5))
        store.receive(snapshot(revision: 2), now: at(95))
        #expect(alerts.calls.count == 1)
    }

    @Test func phoneGoneDuringAPhoneRestSchedulesABuzz() {
        store.receive(snapshot(rest: phoneRest), now: t0)
        #expect(alerts.calls.isEmpty)
        sender.isPhoneReachable = false
        store.phoneReachabilityChanged(now: at(10))
        #expect(alerts.calls == [.schedule(at(90), "next: Set 2 · A")])
        sender.isPhoneReachable = true
        store.phoneReachabilityChanged(now: at(20))
        #expect(alerts.calls.last == .cancel)
    }

    /// The app was closed with the phone out of reach, then launched again in the background.
    @Test func backgroundRelaunchKeepsTheCoveringBuzz() {
        store.receive(snapshot(rest: phoneRest), now: t0)
        sender.isPhoneReachable = false
        store.phoneReachabilityChanged(now: at(10))

        var phone = PhoneReachability(lastKnown: false)
        sender.isPhoneReachable = phone.isReachable
        let reopened = reopenedStore()
        phone.activated(sessionReachable: false, inBackground: true)
        sender.isPhoneReachable = phone.isReachable
        reopened.phoneReachabilityChanged(now: at(20))
        reopened.receive(snapshot(rest: phoneRest), now: at(20)) // the stored one, read again
        #expect(alerts.calls == [.schedule(at(90), "next: Set 2 · A")])
    }

    /// Adds 15 s to the phone's rest and sends it.
    private func addTimeToPhoneRest() throws -> [WatchCommand] {
        store.receive(snapshot(rest: phoneRest), now: t0)
        store.changeRest(by: 15, now: at(10))
        store.flushEdits(now: at(11))
        #expect(alerts.calls.isEmpty)
        return sender.lastSent
    }

    @Test func lostTimeChangeIsCoveredUntilConfirmed() throws {
        let sent = try addTimeToPhoneRest()
        store.liveSendFailed(sent, now: at(12))
        #expect(alerts.calls == [.schedule(at(105), "next: Set 2 · A")])

        reopenedStore().receive(snapshot(revision: 2, rest: phoneRest), now: at(13))
        #expect(alerts.calls.count == 1, "still covered after a relaunch and a snapshot without it")

        let confirmed = phoneRest.ending(at: at(105), changedAt: at(10))
        store.receive(snapshot(revision: 3, rest: confirmed, applied: sent.map(\.id)), now: at(14))
        #expect(alerts.calls.last == .cancel)
    }

    @Test func coverMovesWithFurtherChanges() throws {
        store.liveSendFailed(try addTimeToPhoneRest(), now: at(12))
        store.changeRest(by: 15, now: at(20))
        store.flushEdits(now: at(21))
        #expect(alerts.calls.last == .schedule(at(120), "next: Set 2 · A"))
        let confirmed = phoneRest.ending(at: at(120), changedAt: at(20))
        store.receive(snapshot(revision: 2, rest: confirmed, applied: sender.lastSent.map(\.id)), now: at(22))
        #expect(alerts.calls.last == .cancel)
        // A later change that isn't lost needs no cover.
        store.changeRest(by: 15, now: at(30))
        #expect(alerts.calls.last == .cancel)
    }

    @Test func lateFailureOfAConfirmedChangeIsIgnored() throws {
        let sent = try addTimeToPhoneRest()
        let confirmed = phoneRest.ending(at: at(105), changedAt: at(10))
        store.receive(snapshot(revision: 2, rest: confirmed, applied: sent.map(\.id)), now: at(12))
        store.liveSendFailed(sent, now: at(13))
        #expect(alerts.calls.isEmpty)
    }

    @Test func lostTickOrEditChangesNoAlert() {
        store.receive(snapshot(), now: t0)
        store.turnCurrentSet(.weight, steps: 1, now: at(1))
        store.flushEdits(now: at(2))
        store.liveSendFailed(sender.lastSent, now: at(3))
        #expect(alerts.calls.isEmpty)
        store.tickCurrentSet(now: at(5))
        store.liveSendFailed(sender.lastSent, now: at(6))
        #expect(alerts.calls == [.schedule(at(95), "next: Set 3 · A")], "only the tick's own")
    }

    // MARK: - Offline

    @Test func offlineWhenThePhoneIsGoneOrSlowToConfirm() {
        store.receive(snapshot(), now: t0)
        #expect(store.isOffline(at: t0) == false)
        store.tickCurrentSet(now: at(10))
        #expect(store.isOffline(at: at(15)) == false)
        #expect(store.isOffline(at: at(15.1)))

        store.receive(snapshot(revision: 2, applied: sender.lastSent.map(\.id)), now: at(16))
        #expect(store.isOffline(at: at(30)) == false)
        sender.isPhoneReachable = false
        store.phoneReachabilityChanged(now: at(31))
        #expect(store.isOffline(at: at(31)))
    }

    // MARK: - When to redraw and send

    @Test func nextChangeIsTheEndOfTheRest() {
        #expect(store.nextChange(after: t0) == nil)
        store.receive(snapshot(rest: phoneRest), now: t0)
        #expect(store.nextChange(after: at(1)) == at(90))
        #expect(store.nextChange(after: at(90)) == nil)
    }

    @Test func nextChangeIsWhenAnUnconfirmedCommandTurnsOffline() {
        store.receive(snapshot(), now: t0)
        store.tickCurrentSet(now: at(10))
        #expect(store.nextChange(after: at(10)) == at(15))
        // The rest started by the tick is all that is left to wait for.
        #expect(store.nextChange(after: at(15)) == at(100))
    }

    @Test func lastEditTimeFollowsTheLatestEditUntilItIsSent() {
        store.receive(snapshot(), now: t0)
        #expect(store.lastUnsentEditAt == nil)
        store.turnCurrentSet(.weight, steps: 1, now: at(1))
        store.turnCurrentSet(.reps, steps: 1, now: at(2))
        #expect(store.lastUnsentEditAt == at(2))
        store.flushEdits(now: at(3))
        #expect(store.lastUnsentEditAt == nil)
    }

    @Test func unsentCommandsAreSentAgainWhenThePhoneIsBack() {
        store.resend()
        #expect(sender.batches.isEmpty)
        store.receive(snapshot(), now: t0)
        sender.isPhoneReachable = false
        store.phoneReachabilityChanged(now: at(1))
        store.tickCurrentSet(now: at(5))
        sender.isPhoneReachable = true
        store.phoneReachabilityChanged(now: at(10))
        #expect(sender.batches.count == 2)
        #expect(sender.batches.first == sender.batches.last)
        store.resend()
        #expect(sender.batches.count == 3)
    }

    // MARK: - Saving

    @Test func reopeningAfterRestShowsSet() throws {
        store.receive(snapshot(), now: t0)
        store.tickCurrentSet(now: at(5))
        let reopened = reopenedStore()
        #expect(reopened.unsent == store.unsent)
        #expect(reopened.screen(at: at(50)) == store.screen(at: at(50)))

        guard case let .set(current, next) = reopened.screen(at: at(95)) else { throw UnexpectedScreen() }
        #expect(current.row.id == setIDs[2])
        #expect(next == nil)
        reopened.phoneReachabilityChanged(now: at(96))
        #expect(alerts.calls.count == 1, "nothing new is scheduled")
    }

    @Test func unflushedEditSurvivesARelaunch() {
        store.receive(snapshot(), now: t0)
        store.turnCurrentSet(.weight, steps: 1, now: at(1))
        reopenedStore().resend()
        #expect(sender.lastSent.map(\.action) == [
            .edit(setID: setIDs[1], values: SetValues(weightKg: 70.5, reps: 10)),
        ])
    }

    @Test func unreadableFileStartsEmpty() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: folder.appending(path: "watch.json"))
        let store = reopenedStore()
        #expect(store.screen(at: t0) == .noWorkout)
        store.receive(snapshot(), now: t0)
        #expect(reopenedStore().screen(at: t0) == store.screen(at: t0))
    }

    @Test func failedSaveKeepsTheTick() throws {
        // A plain file where the folder should be makes every save fail.
        try Data().write(to: folder)
        store.receive(snapshot(), now: t0)
        store.tickCurrentSet(now: at(5))
        #expect(try shownRest(at: at(6)).setID == setIDs[1])
        #expect(store.unsent.count == 1)
        #expect(sender.batches.count == 1)
    }
}

/// Remembers what it was asked to send.
@MainActor
private final class FakeSender: CommandSending {
    var isPhoneReachable = true
    private(set) var batches: [[WatchCommand]] = []
    var lastSent: [WatchCommand] { batches.last ?? [] }

    func send(_ commands: [WatchCommand]) {
        batches.append(commands)
    }
}
