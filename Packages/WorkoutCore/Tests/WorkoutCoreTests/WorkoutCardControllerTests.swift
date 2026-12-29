import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

/// Stands in for the Lock Screen and remembers what it was told.
@MainActor
private final class FakePresenter: WorkoutCardShowing {
    enum Call: Equatable {
        case start(WorkoutCard, UUID)
        case update(WorkoutCard)
        case endAll
    }

    struct StartError: Error {}

    var isAllowed = true
    var isAppInForeground = true
    var shown: ShownWorkoutCard?
    var startFails = false
    private(set) var calls: [Call] = []
    /// How many calls had been made when `waitForChanges` was last called. Nil if it never was.
    private(set) var callCountWhenWaited: Int?

    func start(_ card: WorkoutCard, workoutID: UUID) throws {
        calls.append(.start(card, workoutID))
        if startFails { throw StartError() }
        shown = ShownWorkoutCard(workoutID: workoutID, card: card)
    }

    func update(to card: WorkoutCard) {
        calls.append(.update(card))
        shown = shown.map { ShownWorkoutCard(workoutID: $0.workoutID, card: card) }
    }

    func endAll() {
        calls.append(.endAll)
        shown = nil
    }

    func waitForChanges() async { callCountWhenWaited = calls.count }

    func forgetCalls() { calls = [] }
}

/// Stands in for the time until a rest ends: it passes when the test says so.
@MainActor
private final class FakeRestEnd {
    private(set) var waits: [Duration] = []
    var lastWait: Duration? { waits.last }
    private var hasArrived = false
    private var waiting: [AsyncStream<Never>.Continuation] = []

    func wait(for duration: Duration) async throws {
        waits.append(duration)
        if !hasArrived {
            let (stream, continuation) = AsyncStream.makeStream(of: Never.self)
            waiting.append(continuation)
            for await _ in stream {}
        }
        try Task.checkCancellation()
    }

    func arrive() {
        hasArrived = true
        for continuation in waiting { continuation.finish() }
        waiting = []
    }
}

@MainActor
struct WorkoutCardControllerTests {
    private let ctx: ModelContext
    private let defaults = InMemoryDefaults()
    private let notifications = FakeNotifications()
    private let cardioNotifications = FakeNotifications()
    private let rest: RestController
    private let cardio: CardioController
    private let presenter = FakePresenter()
    private let restEnd = FakeRestEnd()
    private let controller: WorkoutCardController

    private let set1 = WorkoutCard(message: .next(values: "40 kg × 10", label: "Set 1 · Cable Test"), rest: nil)
    private let set2 = WorkoutCard(message: .next(values: "45 kg × 8", label: "Set 2 · Cable Test"), rest: nil)

    init() throws {
        ctx = try makeContext()
        rest = RestController(defaults: defaults, notifications: notifications)
        cardio = CardioController(defaults: defaults, notifications: cardioNotifications, rest: rest)
        controller = WorkoutCardController(
            context: ctx, rest: rest, cardio: cardio, presenter: presenter, wait: restEnd.wait
        )
    }

    /// Saves an unfinished workout with two unticked sets, whose card is `set1`.
    @discardableResult
    private func makeWorkout() throws -> Workout {
        let exercise = Exercise(
            name: "Cable Test", primaryMuscles: [], equipment: "", formCues: [], isUnilateral: false, defaultRestSeconds: 90
        )
        ctx.insert(exercise)
        let workout = logWorkout(
            ctx, exercise: exercise, startedAt: .now.addingTimeInterval(-600),
            sets: [(0, nil, .normal, 40, 10), (1, nil, .normal, 45, 8)], finished: false
        )
        for set in workout.sets { set.completedAt = nil }
        try ctx.save()
        return workout
    }

    /// A workout whose card is already on screen, with the calls that put it there forgotten.
    private func makeShownWorkout() throws -> Workout {
        let workout = try makeWorkout()
        controller.start()
        presenter.forgetCalls()
        return workout
    }

    private func tickFirstSet(of workout: Workout) throws -> WorkoutSet {
        let set = try #require(workout.sets.first { $0.setIndex == 0 })
        try WorkoutSession.tick(set, at: .now, in: ctx)
        return set
    }

    /// `card` with the countdown of the rest running now.
    private func addingCurrentRest(to card: WorkoutCard) throws -> WorkoutCard {
        let timer = try #require(rest.timer)
        return WorkoutCard(
            message: card.message, rest: WorkoutCard.Rest(startedAt: timer.startedAt, endsAt: timer.endsAt)
        )
    }

    // MARK: - During a workout

    @Test func startsForAnUnfinishedWorkout() throws {
        let workout = try makeWorkout()
        controller.start()
        #expect(presenter.calls == [.start(set1, workout.id)])
    }

    @Test func updatesWhenTheNextSetChanges() async throws {
        let workout = try makeShownWorkout()
        _ = try tickFirstSet(of: workout)
        await controller.waitForPendingRefresh()
        #expect(presenter.calls == [.update(set2)])
    }

    @Test func sendsNothingWhenUnchanged() async throws {
        let workout = try makeShownWorkout()
        workout.notes = "Felt fine"
        try ctx.save()
        await controller.waitForPendingRefresh()
        controller.refresh()
        #expect(presenter.calls.isEmpty)
    }

    @Test func aTickAndItsRestMakeOneUpdate() async throws {
        let workout = try makeShownWorkout()
        let set = try tickFirstSet(of: workout)
        rest.start(seconds: 90, setID: set.id, label: "Set 2 · Cable Test")
        await controller.waitForPendingRefresh()
        #expect(presenter.calls == [.update(try addingCurrentRest(to: set2))])
    }

    @Test func movingTheEndMovesTheCard() async throws {
        _ = try makeShownWorkout()
        rest.start(seconds: 90, setID: UUID(), label: "")
        await controller.waitForPendingRefresh()
        let oldEnd = try #require(presenter.shown?.card.rest?.endsAt)

        rest.adjust(by: -15)
        await controller.waitForPendingRefresh()
        #expect(presenter.shown?.card.rest?.endsAt == oldEnd.addingTimeInterval(-15))
        #expect(presenter.calls.count == 2)
    }

    /// Nothing clears the rest here, as when the app is open on a screen other than the workout.
    @Test func theCountdownGoesWhenTheRestRunsOut() async throws {
        _ = try makeShownWorkout()
        rest.start(seconds: 90, setID: UUID(), label: "")
        await controller.waitForPendingRefresh()
        #expect(presenter.calls == [.update(try addingCurrentRest(to: set1))])
        presenter.forgetCalls()

        restEnd.arrive()
        await controller.waitForCountdownEnd()
        #expect(presenter.calls == [.update(set1)])
    }

    /// The refresh planned for the old end is dropped, so it can't remove the countdown early.
    @Test func addedTimeMovesTheRefreshToo() async throws {
        _ = try makeShownWorkout()
        rest.start(seconds: 90, setID: UUID(), label: "")
        await controller.waitForPendingRefresh()
        rest.adjust(by: 600)
        await controller.waitForPendingRefresh()
        presenter.forgetCalls()

        restEnd.arrive()
        await controller.waitForCountdownEnd()
        #expect(presenter.calls == [.update(set1)])
        // Longer than the first rest was, however slowly the test runs.
        #expect(try #require(restEnd.lastWait) > .seconds(90))
    }

    @Test func skipClearsTheCountdown() async throws {
        _ = try makeShownWorkout()
        rest.start(seconds: 90, setID: UUID(), label: "")
        await controller.waitForPendingRefresh()
        presenter.forgetCalls()

        await controller.skipRest()
        #expect(rest.timer == nil)
        #expect(presenter.calls == [.update(set1)])
        // The update was made before waiting for the system to take it.
        #expect(presenter.callCountWhenWaited == 1)
    }

    @Test func saysRestOverWhenTheTickedSetsRestRunsOut() async throws {
        let workout = try makeShownWorkout()
        let set = try tickFirstSet(of: workout)
        rest.start(seconds: 90, setID: set.id, label: "Set 2 · Cable Test")
        await controller.waitForPendingRefresh()
        presenter.forgetCalls()

        restEnd.arrive()
        await controller.waitForCountdownEnd()
        #expect(presenter.calls == [.update(WorkoutCard(message: set2.message, rest: nil, heading: "Rest over"))])
    }

    // MARK: - A walk

    /// Adds a 15 min treadmill walk to `workout`, after its sets.
    private func addWalk(to workout: Workout) throws -> WorkoutSet {
        let exercise = makeExercise("Treadmill Walk", muscles: ["cardio"], in: ctx)
        let item = try WorkoutSession.addExercise(exercise, to: workout, in: ctx)
        let walk = try #require(item.sortedSets.first)
        walk.durationMinutes = 15
        try ctx.save()
        return walk
    }

    @Test func showsAWalkAndThenWalkDone() async throws {
        let walk = try addWalk(to: try makeWorkout())
        controller.start()
        presenter.forgetCalls()

        cardio.start(walk, at: .now)
        await controller.waitForPendingRefresh()
        #expect(presenter.shown?.card.isCardio == true)
        #expect(presenter.shown?.card.rest?.endsAt == cardio.countdown?.endsAt)

        restEnd.arrive()
        await controller.waitForCountdownEnd()
        #expect(presenter.shown?.card.heading == "Walk done")
        // The walk's 15 minutes, however slowly the test runs.
        #expect(try #require(restEnd.lastWait) > .seconds(600))
    }

    @Test func waitsForTheEarlierEnd() async throws {
        let walk = try addWalk(to: try makeWorkout())
        controller.start()
        cardio.start(walk, at: .now)
        await controller.waitForPendingRefresh()
        rest.start(seconds: 90, setID: UUID(), label: "")
        await controller.waitForPendingRefresh()

        restEnd.arrive()
        await controller.waitForCountdownEnd()
        #expect(restEnd.waits.contains { $0 <= .seconds(90) })
    }

    // MARK: - The notification

    /// Killed between saving a countdown and scheduling its alert: the launch puts it right.
    @Test func schedulesTheAlertsAgainAtLaunch() throws {
        let walk = try addWalk(to: try makeWorkout())
        cardio.start(walk, at: .now)
        rest.start(seconds: 90, setID: UUID(), label: "")
        let relaunchedRest = RestController(defaults: defaults, notifications: notifications)
        relaunchedRest.restore()
        let relaunchedCardio = CardioController(
            defaults: defaults, notifications: cardioNotifications, rest: relaunchedRest
        )
        relaunchedCardio.restore(at: .now)

        let second = WorkoutCardController(
            context: ctx, rest: relaunchedRest, cardio: relaunchedCardio, presenter: presenter, wait: restEnd.wait
        )
        second.start()
        second.refresh()
        #expect(notifications.scheduleCount == 2)
        #expect(cardioNotifications.scheduleCount == 2)
    }

    // MARK: - The end of a workout

    @Test func endsWhenFinished() async throws {
        let workout = try makeShownWorkout()
        _ = try tickFirstSet(of: workout)
        try WorkoutSession.finish(workout, at: .now, in: ctx)
        await controller.waitForPendingRefresh()
        #expect(presenter.calls == [.endAll])

        // Later saves have nothing left to remove.
        try ctx.save()
        controller.refresh()
        #expect(presenter.calls == [.endAll])
    }

    @Test func endsWhenDiscarded() async throws {
        let workout = try makeShownWorkout()
        try WorkoutSession.discard(workout, in: ctx)
        await controller.waitForPendingRefresh()
        #expect(presenter.calls == [.endAll])
    }

    /// Deleted without going through `WorkoutSession`.
    @Test func endsWhenDeleted() async throws {
        let workout = try makeShownWorkout()
        ctx.delete(workout)
        try ctx.save()
        await controller.waitForPendingRefresh()
        #expect(presenter.calls == [.endAll])
    }

    @Test func removesACardTheSystemEndedWhenTheWorkoutFinishes() async throws {
        // Launched with no workout, so the clean-up at launch is already done when this one starts.
        controller.start()
        let workout = try makeWorkout()
        await controller.waitForPendingRefresh()
        #expect(presenter.shown?.workoutID == workout.id)
        presenter.forgetCalls()

        // After 8 hours the card is no longer live, but still on the Lock Screen.
        presenter.shown = nil
        presenter.isAppInForeground = false
        _ = try tickFirstSet(of: workout)
        await controller.waitForPendingRefresh()
        #expect(presenter.calls.isEmpty)

        try WorkoutSession.finish(workout, at: .now, in: ctx)
        await controller.waitForPendingRefresh()
        #expect(presenter.calls == [.endAll])
    }

    @Test func replacesTheCardWhenAnotherWorkoutStarts() async throws {
        let first = try makeShownWorkout()
        try WorkoutSession.discard(first, in: ctx)
        let second = try makeWorkout()
        await controller.waitForPendingRefresh()
        #expect(presenter.calls == [.start(set1, second.id)])
    }

    // MARK: - Leftovers at launch

    @Test func takesOverALeftoverCard() throws {
        let workout = try makeWorkout()
        presenter.shown = ShownWorkoutCard(workoutID: workout.id, card: set2)
        controller.start()
        #expect(presenter.calls == [.update(set1)])
    }

    @Test func leavesAnUpToDateLeftoverCardAlone() throws {
        let workout = try makeWorkout()
        presenter.shown = ShownWorkoutCard(workoutID: workout.id, card: set1)
        controller.start()
        #expect(presenter.calls.isEmpty)
    }

    /// In the foreground, starting the new card removes the old one; otherwise it is only removed.
    @Test(arguments: [true, false])
    func removesALeftoverFromAnotherWorkout(isAppInForeground: Bool) throws {
        let workout = try makeWorkout()
        presenter.shown = ShownWorkoutCard(workoutID: UUID(), card: set2)
        presenter.isAppInForeground = isAppInForeground
        controller.start()
        #expect(presenter.calls == [isAppInForeground ? .start(set1, workout.id) : .endAll])
    }

    @Test func removesALeftoverFromAnotherWorkoutWhenTheStartFails() throws {
        let workout = try makeWorkout()
        presenter.shown = ShownWorkoutCard(workoutID: UUID(), card: set2)
        presenter.startFails = true
        controller.start()
        #expect(presenter.calls == [.start(set1, workout.id), .endAll])
    }

    /// Also when the system had ended it, so it isn't reported as shown.
    @Test(arguments: [true, false])
    func removesALeftoverWithNoWorkout(isShown: Bool) {
        presenter.shown = isShown ? ShownWorkoutCard(workoutID: UUID(), card: set1) : nil
        controller.start()
        controller.refresh()
        #expect(presenter.calls == [.endAll])
    }

    // MARK: - Swiped away, turned off, failed

    @Test func aSwipedAwayCardComesBackInTheForeground() throws {
        let workout = try makeShownWorkout()
        presenter.shown = nil
        controller.cardWasDismissed()
        #expect(presenter.calls == [.start(set1, workout.id)])
    }

    @Test func aSwipedAwayCardWaitsInTheBackground() throws {
        let workout = try makeShownWorkout()
        presenter.isAppInForeground = false
        presenter.shown = nil
        controller.cardWasDismissed()
        #expect(presenter.calls.isEmpty)

        presenter.isAppInForeground = true
        controller.appBecameActive()
        #expect(presenter.calls == [.start(set1, workout.id)])
    }

    @Test func triesNothingWhenTurnedOff() throws {
        try makeWorkout()
        presenter.isAllowed = false
        controller.start()
        controller.appBecameActive()
        #expect(presenter.calls.isEmpty)
    }

    @Test func aFailedStartIsNotRepeatedUntilActiveAgain() async throws {
        let workout = try makeWorkout()
        presenter.startFails = true
        controller.start()
        _ = try tickFirstSet(of: workout)
        await controller.waitForPendingRefresh()
        #expect(presenter.calls == [.start(set1, workout.id)])

        presenter.startFails = false
        controller.appBecameActive()
        #expect(presenter.calls == [.start(set1, workout.id), .start(set2, workout.id)])
    }
}
