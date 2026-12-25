import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

/// Collects the snapshots a test would send.
@MainActor
private final class Outbox {
    var sent: [WorkoutSnapshot] = []
}

@MainActor
struct PhoneSyncTests {
    private let ctx: ModelContext
    private let defaults = InMemoryDefaults()
    private let rest = FakeRest()
    private let sync: PhoneSync
    private let workout: Workout
    /// Three unticked sets of one exercise, 70 kg × 10 with 90 s of rest.
    private let sets: [WorkoutSet]
    private let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    init() throws {
        ctx = try makeContext()
        workout = try Self.startWorkout(at: t0, in: ctx)
        sets = workout.sortedExercises[0].sortedSets
        sync = PhoneSync(context: ctx, rest: rest, defaults: defaults)
        _ = try sync.storeChanged(now: t0)
    }

    private static func startWorkout(at date: Date, in ctx: ModelContext) throws -> Workout {
        let exercise = Exercise(
            name: "Lat Pulldown", primaryMuscles: [], equipment: "cable",
            formCues: [], isUnilateral: false, defaultRestSeconds: 90
        )
        ctx.insert(exercise)
        let workout = logWorkout(
            ctx, exercise: exercise, startedAt: date,
            sets: (0..<3).map { ($0, nil, .normal, 70, 10) }, finished: false
        )
        for set in workout.sets { set.completedAt = nil }
        try ctx.save()
        return workout
    }

    // MARK: - Helpers

    /// `t0` plus some seconds.
    private func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }

    private func command(_ action: WatchCommand.Action, at date: Date) -> WatchCommand {
        WatchCommand(id: UUID(), workoutID: workout.id, madeAt: date, action: action)
    }

    /// A tick of the set at `index`, showing `kg` × 8; `changedAt` is when those numbers were turned, if they were.
    private func tick(
        _ index: Int, at date: Date, kg: Double? = 60, reps: Int? = 8, changedAt: Date? = nil
    ) -> WatchCommand {
        command(
            .tick(setID: sets[index].id, values: SetValues(weightKg: kg, reps: reps), valuesChangedAt: changedAt),
            at: date
        )
    }

    private func phoneRest(after index: Int, startedAt: Date) -> RestTimer {
        RestTimer(setID: sets[index].id, startedAt: startedAt, seconds: 90, nextLabel: "Set 2 · Lat Pulldown")
    }

    private func row(_ index: Int, in snapshot: WorkoutSnapshot) throws -> WorkoutSnapshot.Row {
        try #require(snapshot.workout?.exercises.first?.rows[index])
    }

    // MARK: - Following saves

    /// The app calls `storeChanged` from inside `ModelContext.didSave`. This checks that the notification comes
    /// before `save` returns, and that finishing (which deletes rows) and discarding can be read from within it.
    @Test func followsEverySaveFromInsideDidSave() throws {
        let container = try WorkoutStore.makeContainer(inMemory: true)
        let main = container.mainContext
        let workout = try Self.startWorkout(at: t0, in: main)
        let sync = PhoneSync(context: main, rest: rest, defaults: InMemoryDefaults())
        _ = try sync.currentSnapshot(now: t0)

        let outbox = Outbox()
        let now = t0
        let observer = NotificationCenter.default.addObserver(
            forName: ModelContext.didSave, object: main, queue: nil
        ) { _ in
            MainActor.assumeIsolated {
                do {
                    if let snapshot = try sync.storeChanged(now: now) { outbox.sent.append(snapshot) }
                } catch {
                    Issue.record(error)
                }
            }
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        try WorkoutSession.tick(workout.sortedExercises[0].sortedSets[0], at: at(5), in: main)
        #expect(outbox.sent.count == 1)
        #expect(outbox.sent.last?.workout?.exercises.first?.rows.first?.completedAt == at(5))

        try WorkoutSession.finish(workout, at: at(60), in: main)
        #expect(outbox.sent.count == 2)
        #expect(outbox.sent.last?.workout == nil)
        #expect(sync.record.closedWorkouts.map(\.ending) == [.finished])

        let second = try Self.startWorkout(at: at(100), in: main)
        #expect(outbox.sent.last?.workout?.id == second.id)
        try WorkoutSession.discard(second, in: main)
        #expect(outbox.sent.last?.workout == nil)
        #expect(sync.record.closedWorkouts.map(\.ending) == [.finished, .discardedEmpty])
    }

    // MARK: - Ticks

    @Test func tickLogsTheSetAndStartsAWatchOwnedRest() throws {
        let command = tick(0, at: at(5), changedAt: at(4))
        let snapshot = try sync.receive([command], now: at(6))

        #expect(sets[0].completedAt == at(5))
        #expect(sets[0].weightKg == 60)
        #expect(sets[0].reps == 8)
        #expect(ctx.hasChanges == false)

        let timer = try #require(rest.timer)
        #expect(timer.owner == .watch)
        #expect(timer.setID == sets[0].id)
        #expect(timer.startedAt == at(5))
        #expect(timer.endsAt == at(95))
        #expect(timer.nextLabel == "Set 2 · Lat Pulldown")

        #expect(snapshot.rest == timer)
        #expect(snapshot.appliedCommandIDs == [command.id])
        let ticked = try row(0, in: snapshot)
        #expect(ticked.completedAt == at(5))
        #expect(ticked.tickChangedAt == at(5))
        #expect(ticked.valuesChangedAt == at(4))
    }

    @Test func tickRecordsActualRestOnThePreviousSet() throws {
        try WorkoutSession.tick(sets[0], at: at(10), in: ctx)
        _ = try sync.receive([tick(1, at: at(130))], now: at(131))
        #expect(sets[0].actualRestSeconds == 120)
    }

    @Test func sameCommandTwiceChangesNothing() throws {
        let command = tick(0, at: at(5), changedAt: at(5))
        _ = try sync.receive([command, command], now: at(6))
        // Rest skipped and weight corrected on the phone since.
        rest.timer = nil
        sets[0].weightKg = 65
        try ctx.save()

        let snapshot = try sync.receive([command], now: at(7))
        #expect(sets[0].completedAt == at(5))
        #expect(sets[0].weightKg == 65)
        #expect(rest.timer == nil)
        #expect(rest.replaceCount == 1)
        #expect(snapshot.appliedCommandIDs == [command.id])
    }

    @Test(arguments: [true, false])
    func commandsArrivingOutOfOrder(inOneBatch: Bool) throws {
        let first = tick(0, at: at(10))
        let second = tick(1, at: at(120))
        if inOneBatch {
            _ = try sync.receive([second, first], now: at(125))
        } else {
            _ = try sync.receive([second], now: at(124))
            _ = try sync.receive([first], now: at(125))
        }
        #expect(sets[0].completedAt == at(10))
        #expect(sets[1].completedAt == at(120))
        #expect(sets[0].actualRestSeconds == 110)
        #expect(sets[1].actualRestSeconds == nil)
        #expect(rest.timer?.setID == sets[1].id)
    }

    @Test func bothTickedKeepsTheEarlierTime() throws {
        try WorkoutSession.tick(sets[0], at: at(20), in: ctx)
        let phoneTimer = phoneRest(after: 0, startedAt: at(20))
        rest.timer = phoneTimer
        _ = try sync.storeChanged(now: at(20))

        _ = try sync.receive([tick(0, at: at(10), changedAt: at(9))], now: at(30))
        #expect(sets[0].completedAt == at(10))
        #expect(sets[0].weightKg == 60)
        #expect(rest.timer == phoneTimer)
        #expect(rest.replaceCount == 0)
    }

    @Test(arguments: [(nil, "no reps on either device"), (5.0, "numbers turned, but still no reps")])
    func blankTickIsAcknowledgedAndDropped(changedAt: Double?, reason: String) throws {
        sets[0].reps = nil
        try ctx.save()
        let base = try #require(try sync.storeChanged(now: at(1)))

        let blank = tick(0, at: at(5), reps: nil, changedAt: changedAt.map(at))
        let snapshot = try sync.receive([blank], now: at(6))
        #expect(base.overlaying([blank], now: at(6)) == base)
        #expect(sets[0].completedAt == nil)
        #expect(sets[0].weightKg == 70)
        #expect(rest.timer == nil)
        #expect(snapshot.appliedCommandIDs == [blank.id])
    }

    @Test(arguments: [(nil, "numbers only shown"), (9.0, "numbers turned on the Watch")])
    func tickBringsBackRepsClearedOnThePhone(changedAt: Double?, reason: String) throws {
        sets[0].reps = nil
        try ctx.save()
        let cleared = try #require(try sync.storeChanged(now: at(20)))

        let command = tick(0, at: at(10), changedAt: changedAt.map(at))
        let shown = cleared.overlaying([command], now: at(30))
        let answer = try sync.receive([command], now: at(30))
        #expect(sets[0].completedAt == at(10))
        #expect(sets[0].reps == 8)
        #expect(sets[0].weightKg == 60)
        #expect(try row(0, in: answer).valuesChangedAt == at(10))
        #expect(answer.workout == shown.workout)
        #expect(answer.rest == shown.rest)
    }

    @Test func cardioTickBringsBackMinutesClearedOnThePhone() throws {
        sets[0].exercise?.primaryMuscles = ["cardio"]
        sets[0].values = SetValues(speedKmh: 5)
        try ctx.save()
        let cleared = try #require(try sync.storeChanged(now: at(20)))

        let walk = SetValues(durationMinutes: 15, speedKmh: 5.5, inclinePercent: 8)
        let walked = command(.tick(setID: sets[0].id, values: walk, valuesChangedAt: nil), at: at(10))
        let shown = cleared.overlaying([walked], now: at(30))
        let answer = try sync.receive([walked], now: at(30))
        #expect(sets[0].completedAt == at(10))
        #expect(sets[0].values == walk)
        #expect(answer.workout == shown.workout)
    }

    // MARK: - Phone changes against Watch changes

    @Test func phoneEditThenOlderWatchTick() throws {
        sets[0].weightKg = 72.5
        try ctx.save()
        _ = try sync.storeChanged(now: at(20))

        _ = try sync.receive([tick(0, at: at(10), changedAt: at(9))], now: at(30))
        #expect(sets[0].completedAt == at(10))
        #expect(sets[0].weightKg == 72.5)
    }

    @Test func phoneEditNotReportedYetStillBeatsAnOlderWatchEdit() throws {
        // Typed on the phone, but neither saved nor reported when the command arrives.
        sets[0].weightKg = 72.5
        let edit = command(.edit(setID: sets[0].id, values: SetValues(weightKg: 60, reps: 8)), at: at(10))
        let snapshot = try sync.receive([edit], now: at(30))
        #expect(sets[0].weightKg == 72.5)
        #expect(try row(0, in: snapshot).valuesChangedAt == at(30))
    }

    @Test func newerWatchEditChangesTheNumbers() throws {
        let edit = command(.edit(setID: sets[0].id, values: SetValues(weightKg: 60, reps: 8)), at: at(10))
        _ = try sync.receive([edit], now: at(11))
        #expect(sets[0].weightKg == 60)
        #expect(sets[0].reps == 8)
        #expect(sets[0].completedAt == nil)
    }

    @Test func phoneUntickBeatsAnOlderWatchTick() throws {
        try WorkoutSession.tick(sets[0], at: at(5), in: ctx)
        _ = try sync.storeChanged(now: at(5))
        try WorkoutSession.untick(sets[0], in: ctx)
        _ = try sync.storeChanged(now: at(20))

        _ = try sync.receive([tick(0, at: at(10))], now: at(30))
        #expect(sets[0].completedAt == nil)
        #expect(rest.timer == nil)
    }

    @Test func commandForDeletedSetIsAcknowledged() throws {
        let lateTick = tick(0, at: at(10))
        let nextTick = tick(1, at: at(15))
        try WorkoutSession.deleteSet(sets[0], in: ctx)

        let snapshot = try sync.receive([lateTick, nextTick], now: at(20))
        #expect(workout.sets.count == 2)
        #expect(sets[1].completedAt == at(15))
        #expect(Set(snapshot.appliedCommandIDs) == [lateTick.id, nextTick.id])
    }

    @Test func commandForAnotherWorkoutIsAcknowledgedAndDropped() throws {
        let other = WatchCommand(
            id: UUID(), workoutID: UUID(), madeAt: at(5),
            action: .tick(setID: sets[0].id, values: SetValues(reps: 8), valuesChangedAt: at(5))
        )
        let snapshot = try sync.receive([other], now: at(6))
        #expect(sets[0].completedAt == nil)
        #expect(snapshot.appliedCommandIDs == [other.id])
    }

    // MARK: - Rest

    @Test func staleSkipKeepsThePhonesNewerRest() throws {
        let newer = phoneRest(after: 1, startedAt: at(20))
        rest.timer = newer
        let skips = [
            command(.skipRest(setID: sets[0].id), at: at(25)), // meant for the rest before this one
            command(.skipRest(setID: sets[1].id), at: at(10)), // made before this rest changed
        ]
        _ = try sync.receive(skips, now: at(30))
        #expect(rest.timer == newer)
        #expect(rest.replaceCount == 0)
    }

    @Test func tickWhoseRestIsOverStartsNone() throws {
        let snapshot = try sync.receive([tick(0, at: at(5))], now: at(300))
        #expect(sets[0].completedAt == at(5))
        #expect(snapshot.rest == nil)
        #expect(rest.replaceCount == 0)
    }

    @Test func restThatRanOutByItselfIsNotReplaced() throws {
        // Replacing it would cancel the "Rest over" notification that is due right now.
        rest.timer = phoneRest(after: 0, startedAt: t0)
        let edit = command(.edit(setID: sets[1].id, values: SetValues(weightKg: 60, reps: 8)), at: at(80))
        let snapshot = try sync.receive([edit], now: at(90))
        #expect(snapshot.rest == nil)
        #expect(rest.replaceCount == 0)
    }

    /// The rest of set 1 (90 s from `t0`) ran out, the screen cleared it, and only then a "+15" made in time arrives.
    @Test(arguments: [false, true])
    func addedTimeArrivingAfterTheRestWasClearedStillCounts(phoneEditInBetween: Bool) throws {
        rest.timer = phoneRest(after: 0, startedAt: t0)
        _ = try sync.storeChanged(now: t0)
        rest.timer = nil
        _ = try sync.storeChanged(now: at(91))
        if phoneEditInBetween {
            sets[2].weightKg = 65
            try ctx.save()
            #expect(try sync.storeChanged(now: at(92))?.rest == nil)
        }

        let longer = command(.setRestEnd(setID: sets[0].id, endsAt: at(105)), at: at(80))
        let snapshot = try sync.receive([longer], now: at(95))
        #expect(rest.timer?.endsAt == at(105))
        #expect(snapshot.rest == rest.timer)
        #expect(rest.replaceCount == 1)
    }

    /// The tick and its "+15" can come in separate deliveries, both after the rest's first end.
    @Test func addedTimeArrivingAfterALateTickStillCounts() throws {
        _ = try sync.receive([tick(0, at: t0)], now: at(91))
        #expect(rest.replaceCount == 0)
        _ = try sync.receive([command(.setRestEnd(setID: sets[0].id, endsAt: at(105)), at: at(80))], now: at(95))
        #expect(rest.timer?.endsAt == at(105))
    }

    @Test(arguments: [50.0, 95.0])
    func restSkippedOnThePhoneStaysSkipped(arrivesAt: Double) throws {
        rest.timer = phoneRest(after: 0, startedAt: t0)
        _ = try sync.storeChanged(now: t0)
        rest.timer = nil
        _ = try sync.storeChanged(now: at(40))

        let longer = command(.setRestEnd(setID: sets[0].id, endsAt: at(105)), at: at(30))
        let snapshot = try sync.receive([longer], now: at(arrivesAt))
        #expect(snapshot.rest == nil)
        #expect(rest.timer == nil)
        #expect(rest.replaceCount == 0)
    }

    @Test func clearedRestThatNothingExtendsIsNotReplaced() throws {
        rest.timer = phoneRest(after: 0, startedAt: t0)
        _ = try sync.storeChanged(now: t0)
        rest.timer = nil
        let tooShort = command(.setRestEnd(setID: sets[0].id, endsAt: at(93)), at: at(80))
        let snapshot = try sync.receive([tooShort], now: at(95))
        #expect(snapshot.rest == nil)
        #expect(rest.replaceCount == 0)
    }

    /// The Watch shows its own changes at once; the phone's answer must not make the screen jump.
    @Test func phoneEndsUpWithWhatTheWatchShows() throws {
        try WorkoutSession.tick(sets[0], at: at(10), in: ctx)
        rest.timer = phoneRest(after: 0, startedAt: at(10))
        let base = try sync.currentSnapshot(now: at(10))
        let commands = [
            command(.setRestEnd(setID: sets[0].id, endsAt: at(130)), at: at(20)),
            command(.edit(setID: sets[1].id, values: SetValues(weightKg: 65, reps: 9)), at: at(30)),
            tick(1, at: at(40)),
            command(.setRestEnd(setID: sets[1].id, endsAt: at(200)), at: at(50)),
            tick(0, at: at(5), changedAt: at(55)),
        ]
        // The first rest length alone would be over at 150 s; the change at 50 s keeps it going.
        let shown = base.overlaying(commands, now: at(150))
        let answer = try sync.receive(commands, now: at(150))
        #expect(answer.workout == shown.workout)
        #expect(answer.rest == shown.rest)
        #expect(rest.timer == shown.rest)
        #expect(answer.rest?.endsAt == at(200))
    }

    // MARK: - What gets sent

    @Test func unchangedStoreSendsNothing() throws {
        #expect(try sync.storeChanged(now: at(1)) == nil)
        sets[0].reps = 12
        try ctx.save()
        let changed = try #require(try sync.storeChanged(now: at(2)))
        #expect(try row(0, in: changed).valuesChangedAt == at(2))
        #expect(try row(0, in: changed).tickChangedAt == nil)
        #expect(try sync.storeChanged(now: at(3)) == nil)
    }

    @Test func restChangeSendsASnapshot() throws {
        rest.timer = phoneRest(after: 0, startedAt: t0)
        #expect(try sync.storeChanged(now: at(1))?.rest == rest.timer)
        #expect(try sync.storeChanged(now: at(2)) == nil)
        // The Watch sees for itself that a rest has run out.
        rest.timer = nil
        #expect(try sync.storeChanged(now: at(90)) == nil)
    }

    @Test func finishingSendsNoWorkout() throws {
        try WorkoutSession.tick(sets[0], at: at(5), in: ctx)
        _ = try sync.storeChanged(now: at(5))
        try WorkoutSession.finish(workout, at: at(60), in: ctx)
        let snapshot = try #require(try sync.storeChanged(now: at(60)))
        #expect(snapshot.workout == nil)
    }

    @Test func revisionStartsFromTheClock() throws {
        let fresh = PhoneSync(context: ctx, rest: rest, defaults: InMemoryDefaults())
        let first = try #require(try fresh.storeChanged(now: t0))
        #expect(first.revision >= 1_700_000_000_000)
        // Same moment, then a clock set back: still increasing.
        let second = try fresh.currentSnapshot(now: t0)
        #expect(second.revision > first.revision)
        let third = try fresh.receive([], now: at(-100))
        #expect(third.revision > second.revision)
    }

    // MARK: - Callbacks, relaunch and failure

    /// The app calls `storeChanged` on every save and every rest change, so also in the middle of `receive`.
    @Test func callbacksDuringReceiveAreNotPhoneEdits() throws {
        var answers: [WorkoutSnapshot?] = []
        let callBack: @MainActor () -> Void = { [sync, t0] in
            do {
                answers.append(try sync.storeChanged(now: t0.addingTimeInterval(50)))
            } catch {
                Issue.record(error)
            }
        }
        rest.onReplace = callBack
        let observer = NotificationCenter.default.addObserver(
            forName: ModelContext.didSave, object: ctx, queue: nil
        ) { _ in
            MainActor.assumeIsolated { callBack() }
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        _ = try sync.receive([tick(0, at: at(5), changedAt: at(4))], now: at(6))
        #expect(answers.count >= 2, "once for the save, once for the rest")
        #expect(answers.allSatisfy { $0 == nil })
        #expect(try sync.storeChanged(now: at(60)) == nil)

        let ticked = try row(0, in: sync.currentSnapshot(now: at(61)))
        #expect(ticked.tickChangedAt == at(5))
        #expect(ticked.valuesChangedAt == at(4))
    }

    @Test func recordSurvivesRelaunch() throws {
        // A dropped tick would work the second time, once the set has reps: only its id tells it is a replay.
        sets[0].reps = nil
        try ctx.save()
        let dropped = tick(0, at: at(5), reps: nil)
        let before = try sync.receive([dropped], now: at(6))
        sets[0].reps = 10
        try ctx.save()

        let relaunched = PhoneSync(context: ctx, rest: rest, defaults: defaults)
        let after = try relaunched.receive([dropped], now: at(7))
        #expect(sets[0].completedAt == nil)
        #expect(after.appliedCommandIDs == [dropped.id])
        // Changed while the app was closed, as far as the record can tell.
        #expect(try row(0, in: after).valuesChangedAt == at(7))
        #expect(after.revision > before.revision)
    }

    @Test func aNewWorkoutStartsWithoutChangeTimes() throws {
        _ = try sync.receive([tick(0, at: at(5), changedAt: at(4))], now: at(6))
        try WorkoutSession.discard(workout, in: ctx)
        let next = try Self.startWorkout(at: at(100), in: ctx)
        let snapshot = try #require(try sync.storeChanged(now: at(100)))
        #expect(snapshot.workout?.id == next.id)
        #expect(snapshot.workout?.exercises.first?.rows.allSatisfy { $0.tickChangedAt == nil } == true)
    }

    /// The "save failed … Code=513" line this prints in the test log is expected.
    @Test func failedSaveRecordsNothing() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "test.store")
        let stored = try Self.startWorkout(at: t0, in: ModelContext(WorkoutStore.makeContainer(url: url)))
        let workoutID = stored.id
        let setID = stored.sortedExercises[0].sortedSets[0].id

        // The same store opened read-only, so that every save fails.
        let schema = Schema(versionedSchema: WorkoutSchemaV2.self)
        let readOnly = ModelContext(try ModelContainer(
            for: schema, configurations: ModelConfiguration(schema: schema, url: url, allowsSave: false)
        ))
        let failing = PhoneSync(context: readOnly, rest: rest, defaults: defaults)
        _ = try failing.storeChanged(now: at(1))
        let command = WatchCommand(
            id: UUID(), workoutID: workoutID, madeAt: at(5),
            action: .tick(setID: setID, values: SetValues(weightKg: 60, reps: 8), valuesChangedAt: at(5))
        )

        #expect(throws: (any Error).self) { try failing.receive([command], now: at(6)) }
        #expect(readOnly.hasChanges == false)
        #expect(rest.replaceCount == 0)
        let snapshot = try failing.currentSnapshot(now: at(7))
        #expect(snapshot.appliedCommandIDs.isEmpty)
        let first = try row(0, in: snapshot)
        #expect(first.completedAt == nil)
        #expect(first.values.weightKg == 70)
        #expect(first.valuesChangedAt == nil)
    }
}
