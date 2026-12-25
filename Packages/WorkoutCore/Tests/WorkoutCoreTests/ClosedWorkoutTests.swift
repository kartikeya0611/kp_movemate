import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

/// Watch changes that arrive after their workout was finished, discarded or deleted on the phone.
@MainActor
struct ClosedWorkoutTests {
    private let ctx: ModelContext
    private let defaults = InMemoryDefaults()
    private let rest = FakeRest()
    private let sync: PhoneSync
    private let day: PlanDay
    /// "Push": Bench Press 4 sets, Shoulder Press 4 sets, Dips 3 sets, with 90 s of rest. Nothing ticked.
    private let workout: Workout
    /// Kept apart because a deleted model must not be read.
    private let workoutID: UUID
    /// The ids of all 11 rows in on-screen order, noted at the start because finishing deletes unticked rows.
    private let setIDs: [UUID]
    private let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    init() throws {
        ctx = try makeContext()
        day = Self.makePushDay(in: ctx)
        workout = try WorkoutSession.start(day: day, at: t0, in: ctx)
        workoutID = workout.id
        setIDs = workout.sortedExercises.flatMap(\.sortedSets).map(\.id)
        sync = PhoneSync(context: ctx, rest: rest, defaults: defaults)
        _ = try sync.storeChanged(now: t0)
    }

    // MARK: - Helpers

    private static func makePushDay(in ctx: ModelContext) -> PlanDay {
        let day = PlanDay(name: "Push", sortOrder: 0, notes: nil)
        ctx.insert(day)
        for (order, (name, sets)) in [("Bench Press", 4), ("Shoulder Press", 4), ("Dips", 3)].enumerated() {
            let exercise = Exercise(
                name: name, primaryMuscles: [], equipment: "barbell",
                formCues: [], isUnilateral: false, defaultRestSeconds: 90
            )
            ctx.insert(exercise)
            let item = PlanExercise(
                exercise: exercise, sortOrder: order, targetSets: sets,
                repRangeLow: 8, repRangeHigh: 12, restSeconds: 90, notes: "Slow"
            )
            ctx.insert(item)
            item.planDay = day
        }
        return day
    }

    /// `t0` plus some minutes.
    private func at(_ minutes: Double) -> Date { t0.addingTimeInterval(minutes * 60) }

    private func command(_ action: WatchCommand.Action, at date: Date) -> WatchCommand {
        WatchCommand(id: UUID(), workoutID: workoutID, madeAt: date, action: action)
    }

    /// A tick of the row at `index` in `setIDs`; `changedAt` is when its numbers were turned, if they were.
    private func tick(
        _ index: Int, at date: Date, kg: Double = 60, reps: Int? = 8, changedAt: Date? = nil
    ) -> WatchCommand {
        command(
            .tick(setID: setIDs[index], values: SetValues(weightKg: kg, reps: reps), valuesChangedAt: changedAt),
            at: date
        )
    }

    private func edit(_ index: Int, at date: Date, kg: Double) -> WatchCommand {
        command(.edit(setID: setIDs[index], values: SetValues(weightKg: kg, reps: 8)), at: date)
    }

    private func allWorkouts() throws -> [Workout] {
        try ctx.fetch(FetchDescriptor<Workout>(sortBy: [SortDescriptor(\.startedAt)]))
    }

    /// The stored row at `index` in `setIDs`, or nil if it was deleted.
    private func storedSet(_ index: Int) throws -> WorkoutSet? {
        let id = setIDs[index]
        return try ctx.fetch(FetchDescriptor<WorkoutSet>(predicate: #Predicate { $0.id == id })).first
    }

    /// The workout's stored row ids in on-screen order.
    private func storedIDs() -> [UUID] {
        workout.sortedExercises.flatMap(\.sortedSets).map(\.id)
    }

    private func tickOnPhone(_ index: Int, at date: Date) throws {
        try tickFilled(#require(try storedSet(index)), at: date, in: ctx)
        _ = try sync.storeChanged(now: date)
    }

    private func finish(at date: Date) throws {
        try WorkoutSession.finish(workout, at: date, in: ctx)
        _ = try sync.storeChanged(now: date)
    }

    private func discard(at date: Date) throws {
        try WorkoutSession.discard(workout, in: ctx)
        _ = try sync.storeChanged(now: date)
    }

    /// Replaces the workout by one started 2 minutes in, whose exercises all have left and right rows.
    private func startPairedWorkout() throws -> Workout {
        for item in day.exercises { item.exercise?.isUnilateral = true }
        try discard(at: at(1))
        return try WorkoutSession.start(day: day, at: at(2), in: ctx)
    }

    // MARK: - Finished

    /// The locker case: the Watch was out of reach for the whole workout.
    @Test(arguments: [true, false])
    func tenOfflineTicksSurviveFinish(inOneBatch: Bool) throws {
        try tickOnPhone(3, at: at(8)) // the last set of the first exercise, so the others go before it
        try finish(at: at(30))
        #expect(workout.sets.count == 1)

        let indexes = [0, 1, 2, 4, 5, 6, 7, 8, 9, 10]
        let ticks = indexes.map { tick($0, at: at(Double($0) * 2 + 2), kg: Double(50 + $0)) }
        if inOneBatch {
            _ = try sync.receive(ticks, now: at(40))
        } else {
            for tick in ticks.reversed() { _ = try sync.receive([tick], now: at(40)) }
        }

        #expect(workout.sets.count == 11)
        #expect(workout.sets.allSatisfy { $0.isCompleted })
        #expect(storedIDs() == setIDs)
        let items = workout.sortedExercises
        #expect(items.map { $0.exercise?.name } == ["Bench Press", "Shoulder Press", "Dips"])
        #expect(items.map { $0.sortedSets.map(\.setIndex) } == [[0, 1, 2, 3], [0, 1, 2, 3], [0, 1, 2]])
        #expect(try storedSet(6)?.weightKg == 56)
        // Two minutes between every two ticks, across exercises too.
        let rests = try setIDs.indices.map { try storedSet($0)?.actualRestSeconds }
        #expect(rests == Array(repeating: 120, count: 10) + [nil])
        #expect(workout.finishedAt == at(30))
        #expect(ctx.hasChanges == false)
    }

    @Test func leftAndRightRowsComeBackAsPairs() throws {
        let paired = try startPairedWorkout()
        let rows = paired.sortedExercises[0].sortedSets
        let ids = rows.map(\.id)
        try tickFilled(rows[1], at: at(4), in: ctx) // only the right side of set 1
        _ = try sync.storeChanged(now: at(4))
        try WorkoutSession.finish(paired, at: at(30), in: ctx)

        // Left of set 1, then both sides of set 2.
        let ticks = [(0, 3.0), (2, 6.0), (3, 7.0)].map { index, minutes in
            WatchCommand(
                id: UUID(), workoutID: paired.id, madeAt: at(minutes),
                action: .tick(setID: ids[index], values: SetValues(reps: 8), valuesChangedAt: nil)
            )
        }
        _ = try sync.receive(ticks, now: at(40))

        let restored = paired.sortedExercises[0].sortedSets
        #expect(restored.map(\.id) == Array(ids.prefix(4)))
        #expect(restored.map(\.side) == [.left, .right, .left, .right])
        #expect(restored.map(\.setIndex) == [0, 0, 1, 1])
        #expect(restored.map(\.actualRestSeconds) == [nil, 120, nil, nil], "changing sides is not rest")
    }

    @Test func recreatedExerciseKeepsItsTargets() throws {
        try tickOnPhone(0, at: at(2))
        try finish(at: at(30))
        _ = try sync.receive([tick(4, at: at(10))], now: at(40))

        let set = try #require(try storedSet(4))
        let item = try #require(set.workoutExercise)
        #expect(set.exercise?.name == "Shoulder Press")
        #expect(set.targetRestSeconds == 90)
        #expect(item.exercise === set.exercise)
        #expect(item.targetSets == 4)
        #expect(item.repRangeLow == 8)
        #expect(item.repRangeHigh == 12)
        #expect(item.restSeconds == 90)
        #expect(item.notes == "Slow")
    }

    @Test func lateTickExtendsTheWorkout() throws {
        try tickOnPhone(0, at: at(2))
        try finish(at: at(30))
        _ = try sync.receive([tick(1, at: at(42))], now: at(50))
        #expect(workout.finishedAt == at(42))
        #expect(workout.durationMinutes == 42)
    }

    @Test func earlierLateTickKeepsTheEnd() throws {
        try tickOnPhone(0, at: at(2))
        try finish(at: at(30))
        _ = try sync.receive([tick(1, at: at(20))], now: at(50))
        #expect(workout.sets.count == 2)
        #expect(workout.finishedAt == at(30))
        #expect(workout.durationMinutes == 30)
    }

    /// The Watch can reconnect before the phone app has reported that the workout is finished.
    @Test func receiveNoticesTheFinishItself() throws {
        try tickOnPhone(0, at: at(2))
        try WorkoutSession.finish(workout, at: at(30), in: ctx)
        let answer = try sync.receive([tick(1, at: at(20))], now: at(31))
        #expect(workout.sets.count == 2)
        #expect(answer.workout == nil)
    }

    @Test func lateTickTwiceAddsOneSet() throws {
        try tickOnPhone(0, at: at(2))
        try finish(at: at(30))
        let first = tick(1, at: at(20))
        _ = try sync.receive([first, first], now: at(31))
        _ = try sync.receive([first], now: at(32))
        // The same tick under a new command id.
        let answer = try sync.receive([tick(1, at: at(20))], now: at(33))
        #expect(workout.sets.count == 2)
        #expect(try storedSet(1)?.completedAt == at(20))
        #expect(answer.appliedCommandIDs.count == 2)
    }

    @Test func lateTickOfAKeptRowKeepsTheEarlierTime() throws {
        try tickOnPhone(0, at: at(5))
        try finish(at: at(30))
        _ = try sync.receive([tick(0, at: at(3), kg: 65, changedAt: at(6))], now: at(40))
        #expect(workout.sets.count == 1)
        #expect(try storedSet(0)?.completedAt == at(3))
        #expect(try storedSet(0)?.weightKg == 65)
    }

    @Test func historyEditBeatsAnOlderWatchChange() throws {
        try tickOnPhone(0, at: at(5))
        try finish(at: at(30))
        let set = try #require(try storedSet(0))
        set.weightKg = 72.5
        try ctx.save()
        _ = try sync.receive([edit(0, at: at(6), kg: 60), tick(0, at: at(7), changedAt: at(6))], now: at(40))
        #expect(set.weightKg == 72.5)
        #expect(set.completedAt == at(5))
    }

    @Test func phoneUntickBeatsAnOlderLateTick() throws {
        try tickOnPhone(0, at: at(2))
        try tickOnPhone(1, at: at(4))
        try WorkoutSession.untick(try #require(try storedSet(1)), in: ctx)
        _ = try sync.storeChanged(now: at(10))
        try finish(at: at(30))
        _ = try sync.receive([tick(1, at: at(5))], now: at(40))
        #expect(workout.sets.count == 1)
    }

    @Test func blankLateTickAddsNothing() throws {
        try tickOnPhone(0, at: at(2))
        try finish(at: at(30))
        let blank = tick(4, at: at(10), reps: nil)
        let answer = try sync.receive([blank], now: at(40))
        #expect(workout.exercises.count == 1)
        #expect(answer.appliedCommandIDs == [blank.id])
    }

    @Test func tickOfADeletedExerciseIsDropped() throws {
        try tickOnPhone(0, at: at(2))
        let exercise = try #require(workout.sortedExercises[1].exercise)
        try finish(at: at(30))
        ctx.delete(exercise)
        try ctx.save()
        let lost = tick(4, at: at(10))
        let answer = try sync.receive([lost, tick(1, at: at(12))], now: at(40))
        #expect(storedIDs() == [setIDs[0], setIDs[1]])
        #expect(answer.appliedCommandIDs.contains(lost.id))
    }

    // MARK: - Start moved in History

    /// Moving the start moves every set and the end along, so late ticks must move too.
    @Test(arguments: [-60.0, 60.0])
    func lateTickMovesWithTheStart(movedBy: Double) throws {
        try tickOnPhone(0, at: at(2))
        try finish(at: at(30))
        try WorkoutSession.setStart(workout, to: at(movedBy), in: ctx)
        _ = try sync.receive([tick(1, at: at(4))], now: at(40))

        #expect(storedIDs() == [setIDs[0], setIDs[1]])
        #expect(try storedSet(0)?.completedAt == at(movedBy + 2))
        #expect(try storedSet(0)?.actualRestSeconds == 120)
        #expect(try storedSet(1)?.completedAt == at(movedBy + 4))
        #expect(workout.finishedAt == at(movedBy + 30))
        #expect(workout.durationMinutes == 30)
    }

    /// The set was done on both devices: the earlier time still wins, counted from the new start.
    @Test(arguments: [(3.0, 63.0), (7.0, 65.0)])
    func tickOnBothDevicesMovesWithTheStart(watchMinute: Double, expectedMinute: Double) throws {
        try tickOnPhone(0, at: at(5))
        try finish(at: at(30))
        try WorkoutSession.setStart(workout, to: at(60), in: ctx)
        _ = try sync.receive([tick(0, at: at(watchMinute))], now: at(40))

        #expect(workout.sets.count == 1)
        #expect(try storedSet(0)?.completedAt == at(expectedMinute))
        #expect(workout.finishedAt == at(90))
        #expect(workout.durationMinutes == 30)
    }

    @Test func movingTheStartIsNotATickChange() throws {
        try tickOnPhone(0, at: at(5))
        try finish(at: at(30))
        try WorkoutSession.setStart(workout, to: at(60), in: ctx)
        _ = try sync.receive([edit(0, at: at(6), kg: 65)], now: at(40))
        let row = try #require(sync.record.closedWorkouts.last?.info.exercises.first?.rows.first)
        #expect(row.completedAt == at(5))
        #expect(row.tickChangedAt == at(5))
    }

    @Test func separateBatchesAfterAMoveLineUp() throws {
        try tickOnPhone(1, at: at(4))
        try finish(at: at(30))
        try WorkoutSession.setStart(workout, to: at(-60), in: ctx)
        _ = try sync.receive([tick(4, at: at(42))], now: at(50))
        _ = try sync.receive([tick(0, at: at(2))], now: at(51))

        #expect(storedIDs() == [setIDs[0], setIDs[1], setIDs[4]])
        #expect(try storedSet(0)?.completedAt == at(-58))
        #expect(try storedSet(0)?.actualRestSeconds == 120)
        #expect(try storedSet(1)?.completedAt == at(-56))
        #expect(try storedSet(4)?.completedAt == at(-18))
        #expect(workout.finishedAt == at(-18))
        #expect(workout.durationMinutes == 42)
    }

    // MARK: - Edits

    @Test func editAloneCreatesNothing() throws {
        try tickOnPhone(0, at: at(2))
        try finish(at: at(30))
        _ = try sync.receive([edit(1, at: at(10), kg: 65)], now: at(40))
        #expect(workout.sets.count == 1)
    }

    /// Before or after the tick, the newest numbers win, whatever the tick itself showed.
    @Test(arguments: [9.0, 11.0])
    func editCountsForARowTheBatchRecreates(editedAt: Double) throws {
        try tickOnPhone(0, at: at(2))
        try finish(at: at(30))
        _ = try sync.receive([tick(1, at: at(10)), edit(1, at: at(editedAt), kg: 65)], now: at(40))
        #expect(try storedSet(1)?.weightKg == 65)
        #expect(try storedSet(1)?.completedAt == at(10))
    }

    @Test func editChangesARowThatStillExists() throws {
        try tickOnPhone(0, at: at(2))
        try finish(at: at(30))
        _ = try sync.receive([edit(0, at: at(10), kg: 65)], now: at(40))
        #expect(try storedSet(0)?.weightKg == 65)
        #expect(ctx.hasChanges == false)
    }

    // MARK: - Discarded

    @Test func emptyDiscardComesBack() throws {
        try discard(at: at(30))
        _ = try sync.receive([tick(4, at: at(12))], now: at(40))

        let restored = try #require(try allWorkouts().first)
        #expect(try allWorkouts().count == 1)
        #expect(restored.id == workoutID)
        #expect(restored.title == "Push")
        #expect(restored.planDay === day)
        #expect(restored.source == .app)
        #expect(restored.startedAt == t0)
        #expect(restored.finishedAt == at(12))
        #expect(restored.durationMinutes == 12)
        #expect(restored.sets.map(\.id) == [setIDs[4]])
        #expect(restored.exercises.map { $0.exercise?.name } == ["Shoulder Press"])

        // It now counts as finished: later ticks join it, and deleting it from History is final.
        _ = try sync.receive([tick(0, at: at(14))], now: at(41))
        #expect(restored.sortedExercises.flatMap(\.sortedSets).map(\.id) == [setIDs[0], setIDs[4]])
        #expect(restored.finishedAt == at(14))
        ctx.delete(restored)
        try ctx.save()
        _ = try sync.receive([tick(1, at: at(16))], now: at(42))
        #expect(try allWorkouts().isEmpty)
    }

    @Test func ticksInOneBatchBringBackOneWorkout() throws {
        try discard(at: at(30))
        let ticks = [tick(4, at: at(9)), tick(0, at: at(5)), tick(1, at: at(7))]
        _ = try sync.receive(ticks, now: at(40))

        let restored = try #require(try allWorkouts().first)
        #expect(try allWorkouts().count == 1)
        #expect(restored.exercises.count == 2)
        #expect(restored.sortedExercises.flatMap(\.sortedSets).map(\.id) == [setIDs[0], setIDs[1], setIDs[4]])
        #expect(restored.finishedAt == at(9))
        #expect(restored.durationMinutes == 9)
        #expect(try storedSet(0)?.actualRestSeconds == 120)
    }

    @Test func emptyDiscardStaysGoneWithoutAUsableTick() throws {
        try discard(at: at(30))
        _ = try sync.receive([edit(0, at: at(5), kg: 65), tick(1, at: at(6), reps: nil)], now: at(40))
        #expect(try allWorkouts().isEmpty)
    }

    /// "Finish and start" discards a workout with nothing ticked and starts another before the phone reports either.
    @Test func finishAndStartKeepsLateTicks() throws {
        try WorkoutSession.discard(workout, in: ctx)
        let next = try WorkoutSession.start(day: day, at: at(30), in: ctx)
        let before = SnapshotBuilder.info(for: next)

        let answer = try sync.receive([tick(0, at: at(10))], now: at(31))
        let workouts = try allWorkouts()
        #expect(workouts.count == 2)
        #expect(workouts.first?.finishedAt == at(10))
        #expect(workouts.first?.sets.map(\.id) == [setIDs[0]])
        #expect(SnapshotBuilder.info(for: next) == before)
        #expect(try WorkoutSession.unfinished(in: ctx) === next)
        #expect(answer.workout == before)
    }

    @Test func chosenDiscardStaysDiscarded() throws {
        try tickOnPhone(0, at: at(2))
        try discard(at: at(30))
        let late = tick(1, at: at(10))
        let answer = try sync.receive([late], now: at(40))
        #expect(try allWorkouts().isEmpty)
        #expect(answer.appliedCommandIDs == [late.id])
    }

    // MARK: - Deleted in History

    @Test func deletedFromHistoryStaysDeleted() throws {
        try tickOnPhone(0, at: at(2))
        try finish(at: at(30))
        ctx.delete(workout)
        try ctx.save()
        let late = tick(1, at: at(10))
        let answer = try sync.receive([late], now: at(40))
        #expect(try allWorkouts().isEmpty)
        #expect(answer.appliedCommandIDs == [late.id])
    }

    @Test func setDeletedInHistoryStaysDeleted() throws {
        try tickOnPhone(0, at: at(2))
        try tickOnPhone(1, at: at(4))
        try finish(at: at(30))
        try WorkoutSession.deleteSet(try #require(try storedSet(1)), in: ctx)
        _ = try sync.receive([tick(1, at: at(4))], now: at(40))
        #expect(storedIDs() == [setIDs[0]])
    }

    /// Deleting a set deletes both sides, so a late tick must not bring back one of them.
    @Test func otherSideOfASetDeletedInHistoryStaysDeleted() throws {
        let paired = try startPairedWorkout()
        let rows = paired.sortedExercises[0].sortedSets
        let ids = rows.map(\.id)
        try tickFilled(rows[0], at: at(4), in: ctx) // left of set 1
        try tickFilled(rows[2], at: at(6), in: ctx) // left of set 2
        _ = try sync.storeChanged(now: at(6))
        try WorkoutSession.finish(paired, at: at(30), in: ctx)
        try WorkoutSession.deleteSet(rows[0], in: ctx)

        let ticks = [(1, 5.0), (3, 7.0)].map { index, minutes in
            WatchCommand(
                id: UUID(), workoutID: paired.id, madeAt: at(minutes),
                action: .tick(setID: ids[index], values: SetValues(reps: 8), valuesChangedAt: nil)
            )
        }
        _ = try sync.receive(ticks, now: at(40))
        #expect(paired.sortedExercises[0].sortedSets.map(\.id) == [ids[2], ids[3]])
    }

    @Test func recreatedSetDeletedInHistoryStaysDeleted() throws {
        try tickOnPhone(0, at: at(2))
        try finish(at: at(30))
        _ = try sync.receive([tick(1, at: at(4))], now: at(40))
        try WorkoutSession.deleteSet(try #require(try storedSet(1)), in: ctx)
        _ = try sync.receive([tick(1, at: at(4))], now: at(41))
        #expect(storedIDs() == [setIDs[0]])
    }

    /// The app was killed after saving a workout brought back by a tick, but before recording that it did.
    @Test func restoredWorkoutDeletedInHistoryStaysDeletedAfterACrash() throws {
        try discard(at: at(30))
        let recordBefore = defaults.data(forKey: PhoneSync.storageKey)
        let late = tick(0, at: at(4))
        _ = try sync.receive([late], now: at(40))
        defaults.set(recordBefore, forKey: PhoneSync.storageKey)

        let relaunched = PhoneSync(context: ctx, rest: rest, defaults: defaults)
        _ = try relaunched.receive([late], now: at(41))
        let restored = try #require(try allWorkouts().first)
        #expect(restored.sets.count == 1)
        ctx.delete(restored)
        try ctx.save()
        _ = try relaunched.receive([tick(1, at: at(6))], now: at(42))
        #expect(try allWorkouts().isEmpty)
    }

    @Test(arguments: [true, false])
    func exerciseRemovedOrReplacedInHistoryStaysSo(removed: Bool) throws {
        try tickOnPhone(0, at: at(2))
        try tickOnPhone(4, at: at(4))
        try finish(at: at(30))
        let item = workout.sortedExercises[0]
        if removed {
            try WorkoutSession.remove(item, in: ctx)
        } else {
            let other = try #require(day.sortedExercises[2].exercise)
            try WorkoutSession.replaceExercise(item, with: other, completedAt: t0, in: ctx)
        }
        let before = storedIDs()
        _ = try sync.receive([tick(1, at: at(6))], now: at(40))
        #expect(storedIDs() == before)
    }

    // MARK: - How long it is remembered

    @Test func expiresAfterSevenDays() throws {
        let week: Double = 7 * 24 * 60
        try tickOnPhone(0, at: at(2))
        try finish(at: at(30))
        _ = try sync.receive([tick(1, at: at(10))], now: at(30 + week - 1))
        #expect(workout.sets.count == 2)
        _ = try sync.receive([tick(2, at: at(12))], now: at(30 + week + 1))
        #expect(workout.sets.count == 2)
    }

    @Test(arguments: [(2, 2), (3, 1)])
    func expiresAfterThreeWorkouts(closedSince: Int, expectedSets: Int) throws {
        try tickOnPhone(0, at: at(2))
        try finish(at: at(30))
        for number in 1...closedSince {
            let other = try WorkoutSession.startEmpty(at: at(30 + Double(number)), in: ctx)
            _ = try sync.storeChanged(now: at(30 + Double(number)))
            try WorkoutSession.discard(other, in: ctx)
            _ = try sync.storeChanged(now: at(30.5 + Double(number)))
        }
        _ = try sync.receive([tick(1, at: at(10))], now: at(40))
        #expect(workout.sets.count == expectedSets)
    }

    @Test func remembersClosedWorkoutsAfterARelaunch() throws {
        try discard(at: at(30))
        let relaunched = PhoneSync(context: ctx, rest: rest, defaults: defaults)
        _ = try relaunched.receive([tick(0, at: at(10))], now: at(40))
        #expect(try allWorkouts().count == 1)
    }

    // MARK: - Rest

    @Test func lateTickStartsNoRest() throws {
        try tickOnPhone(0, at: at(2))
        try finish(at: at(30))
        // Recent enough that its 90 s of rest would still be running.
        let answer = try sync.receive([tick(1, at: at(30))], now: at(30.5))
        #expect(workout.sets.count == 2)
        #expect(answer.rest == nil)
        #expect(rest.replaceCount == 0)
    }

    @Test func oldWorkoutsCommandsLeaveTheNewRestAlone() throws {
        try tickOnPhone(0, at: at(2))
        try finish(at: at(30))
        let next = try WorkoutSession.start(day: day, at: at(31), in: ctx)
        let first = try #require(next.sortedExercises.first?.sortedSets.first)
        try tickFilled(first, at: at(32), in: ctx)
        let running = RestTimer(setID: first.id, startedAt: at(32), seconds: 90, nextLabel: "Set 2 · Bench Press")
        rest.timer = running
        _ = try sync.storeChanged(now: at(32))

        // The rest commands even name the new rest's set; only their workout is the old one.
        let answer = try sync.receive(
            [
                tick(1, at: at(32.1)),
                command(.setRestEnd(setID: first.id, endsAt: at(40)), at: at(32.2)),
                command(.skipRest(setID: first.id), at: at(32.3)),
            ],
            now: at(32.5)
        )
        #expect(workout.sets.count == 2)
        #expect(answer.rest == running)
        #expect(rest.timer == running)
        #expect(rest.replaceCount == 0)
    }

    // MARK: - Failure

    /// The "save failed … Code=513" line this prints in the test log is expected.
    @Test func failedSaveIsRetriedWithoutDuplicates() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "test.store")
        let writable = ModelContext(try WorkoutStore.makeContainer(url: url))
        let stored = try WorkoutSession.start(day: Self.makePushDay(in: writable), at: t0, in: writable)
        let late = WatchCommand(
            id: UUID(), workoutID: stored.id, madeAt: at(5),
            action: .tick(
                setID: stored.sortedExercises[0].sortedSets[0].id,
                values: SetValues(weightKg: 60, reps: 8), valuesChangedAt: nil
            )
        )
        let settings = InMemoryDefaults()
        let working = PhoneSync(context: writable, rest: rest, defaults: settings)
        _ = try working.storeChanged(now: t0)
        try WorkoutSession.discard(stored, in: writable)
        _ = try working.storeChanged(now: at(30))

        // The same store opened read-only, so that every save fails.
        let schema = Schema(versionedSchema: WorkoutSchemaV2.self)
        let readOnly = ModelContext(try ModelContainer(
            for: schema, configurations: ModelConfiguration(schema: schema, url: url, allowsSave: false)
        ))
        let failing = PhoneSync(context: readOnly, rest: rest, defaults: settings)
        #expect(throws: (any Error).self) { try failing.receive([late], now: at(40)) }
        #expect(readOnly.hasChanges == false)

        _ = try PhoneSync(context: writable, rest: rest, defaults: settings).receive([late], now: at(41))
        let restored = try writable.fetch(FetchDescriptor<Workout>())
        #expect(restored.count == 1)
        #expect(restored.first?.sets.count == 1)
    }
}
