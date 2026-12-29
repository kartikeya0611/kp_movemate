import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

/// The controllers with fakes around them. Every fake reports to one log, which also notices any moment at which
/// a countdown ran that the phone announces, but no alert was set.
@MainActor
private final class CardStage {
    let ctx: ModelContext
    let workout: Workout
    let set1: WorkoutSet
    let set2: WorkoutSet
    let walk: WorkoutSet
    let defaults = InMemoryDefaults()
    let notifications = FakeNotifications()
    let cardioNotifications = FakeNotifications()
    let presenter = FakePresenter()
    private(set) var rest: RestController
    private(set) var cardio: CardioController
    private(set) var controller: WorkoutCardController

    private(set) var steps: [AlertStep] = []
    /// The steps after which a countdown ran without an alert. Must stay empty.
    private(set) var silentSteps: [AlertStep] = []
    /// The time a test pretends it is, or nil for the real time.
    private var pretendedNow: Date?

    /// A workout in progress whose card is on screen: two unticked sets, then a 15 min walk.
    init() throws {
        ctx = try makeContext()
        workout = logWorkout(
            ctx, exercise: makeExercise("Cable Test", in: ctx), startedAt: .now.addingTimeInterval(-600),
            sets: [(0, nil, .normal, 40, 10), (1, nil, .normal, 45, 8)], finished: false
        )
        for set in workout.sets { set.completedAt = nil }
        set1 = try #require(workout.sets.first { $0.setIndex == 0 })
        set2 = try #require(workout.sets.first { $0.setIndex == 1 })
        let treadmill = makeExercise("Treadmill Walk", muscles: ["cardio"], in: ctx)
        walk = try #require(try WorkoutSession.addExercise(treadmill, to: workout, in: ctx).sortedSets.first)
        walk.durationMinutes = 15
        try ctx.save()

        rest = RestController(defaults: defaults, notifications: notifications)
        cardio = CardioController(defaults: defaults, notifications: cardioNotifications, rest: rest)
        controller = WorkoutCardController(
            context: ctx, rest: rest, cardio: cardio, presenter: presenter, wait: FakeRestEnd().wait
        )
        notifications.onCall = { [unowned self] in record($0) }
        cardioNotifications.onCall = { [unowned self] in record($0) }
        presenter.onCall = { [unowned self] in record($0) }
        cardio.follow(ctx)
        controller.start()
        forgetSteps()
    }

    private func record(_ step: AlertStep) {
        steps.append(step)
        let now = pretendedNow ?? .now
        let ends = [rest.phoneAnnouncesAt, cardio.phoneAnnouncesAt].compactMap(\.self).filter { $0 > now }
        let alerts = alertTimes(after: now)
        // Each end needs an alert of its own time, so the walk's can't hide that the rest's is missing.
        let isSilent = ends.contains { end in !alerts.contains { isNear($0, end) } }
        if isSilent { silentSteps.append(step) }
    }

    func forgetSteps() {
        steps = []
        presenter.forgetCalls()
    }

    /// When an alert is still to come after `date`: from the notifications and from a pair.
    func alertTimes(after date: Date) -> [Date] {
        [notifications.pendingAt, cardioNotifications.pendingAt, presenter.shown?.pair?.endsAt]
            .compactMap(\.self).filter { $0 > date }
    }

    /// The fake notification is off by the time the test takes.
    private func isNear(_ alert: Date, _ end: Date) -> Bool {
        abs(alert.timeIntervalSince(end)) < 5
    }

    // MARK: - What happens in the app

    /// Ticks `set` and starts the rest after it, as the workout screen does.
    func tick(_ set: WorkoutSet, label: String = "Set 2 · Cable Test") throws {
        try WorkoutSession.tick(set, at: .now, in: ctx)
        rest.start(seconds: 90, setID: set.id, label: label)
    }

    /// Ticks the first set in the foreground, so a pair is on screen.
    func showRestPair() async throws {
        try tick(set1)
        await settle()
        try #require(presenter.shown?.pair != nil)
        forgetSteps()
    }

    func showWalkPair() async throws {
        cardio.start(walk, at: .now)
        await settle()
        try #require(presenter.shown?.pair != nil)
        forgetSteps()
    }

    /// Refreshes as if it were `date`.
    func refresh(at date: Date) {
        pretendedNow = date
        controller.refresh(now: date)
        pretendedNow = nil
    }

    func settle() async { await controller.waitForPendingRefresh() }

    /// The app is killed and opened again. The Lock Screen and the notifications stay.
    /// Refreshes of the old controllers must have settled, and nothing may be saved afterwards.
    func relaunch() {
        rest = RestController(defaults: defaults, notifications: notifications)
        rest.restore()
        cardio = CardioController(defaults: defaults, notifications: cardioNotifications, rest: rest)
        cardio.restore(at: .now)
        cardio.follow(ctx)
        controller = WorkoutCardController(
            context: ctx, rest: rest, cardio: cardio, presenter: presenter, wait: FakeRestEnd().wait
        )
        controller.start()
    }

    // MARK: - Checks

    /// Exactly one alert is set, for the end of the running countdown, and there was one at every step.
    func expectOneAlert(sourceLocation: SourceLocation = #_sourceLocation) throws {
        let end = try #require(cardio.countdown?.endsAt ?? rest.timer?.endsAt, sourceLocation: sourceLocation)
        let times = alertTimes(after: .now)
        #expect(times.count == 1, sourceLocation: sourceLocation)
        #expect(times.allSatisfy { isNear($0, end) }, sourceLocation: sourceLocation)
        #expect(silentSteps.isEmpty, sourceLocation: sourceLocation)
    }

    func expectNoAlert(after date: Date = .now, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(alertTimes(after: date).isEmpty, sourceLocation: sourceLocation)
        #expect(silentSteps.isEmpty, sourceLocation: sourceLocation)
    }
}

/// When the end of a countdown is announced by a pair of cards, and when by the notification.
@MainActor
struct WorkoutCardControllerPairTests {
    /// Something that needs a new pair while a rest runs.
    enum Change: CaseIterable {
        case more, less, nextSetEdited, anotherSetTicked
    }

    /// Why no pair can be started.
    enum Obstacle: CaseIterable {
        case turnedOff, pairFails, inTheBackground
    }

    enum Ending: CaseIterable {
        case finished, discarded
    }

    private let stage: CardStage
    private var presenter: FakePresenter { stage.presenter }

    private let set2Message = WorkoutCard.Message.next(values: "45 kg × 8", label: "Set 2 · Cable Test")

    init() throws {
        stage = try CardStage()
    }

    private func apply(_ change: Change) throws {
        switch change {
        case .more: stage.rest.adjust(by: 15)
        case .less: stage.rest.adjust(by: -15)
        case .nextSetEdited:
            stage.set2.weightKg = 50
            try stage.ctx.save()
        case .anotherSetTicked: try stage.tick(stage.set2, label: "Treadmill Walk")
        }
    }

    // MARK: - With the app on screen

    @Test func aTickStartsAPair() async throws {
        try stage.tick(stage.set1)
        await stage.settle()

        let timer = try #require(stage.rest.timer)
        #expect(stage.steps == [.notify, .startPair, .cancel])
        #expect(presenter.shown?.pair == CardPair(
            counting: WorkoutCard(
                message: set2Message, rest: WorkoutCard.Rest(startedAt: timer.startedAt, endsAt: timer.endsAt)
            ),
            after: WorkoutCard(message: set2Message, rest: nil, heading: "Rest over"),
            endsAt: timer.endsAt, alertTitle: "Rest over", alertBody: "next: Set 2 · Cable Test"
        ))
        try stage.expectOneAlert()

        stage.controller.refresh()
        #expect(stage.steps.count == 3)
    }

    @Test(arguments: Change.allCases)
    func aChangeStartsANewPair(_ change: Change) async throws {
        try await stage.showRestPair()
        let old = presenter.shown?.pair

        try apply(change)
        await stage.settle()
        #expect(stage.steps == [.notify, .startPair, .cancel])
        #expect(presenter.shown?.pair != old)
        #expect(presenter.shown?.pair?.endsAt == stage.rest.timer?.endsAt)
        try stage.expectOneAlert()
    }

    /// The rest still has the label from its start, but the alert names the same set as the card.
    @Test func theAlertNamesTheSetThatIsNextNow() async throws {
        try await stage.showRestPair()
        #expect(presenter.shown?.pair?.alertBody == "next: Set 2 · Cable Test")

        try WorkoutSession.untick(stage.set1, in: stage.ctx)
        await stage.settle()
        let pair = try #require(presenter.shown?.pair)
        #expect(pair.after.message == .next(values: "40 kg × 10", label: "Set 1 · Cable Test"))
        #expect(pair.alertBody == "next: Set 1 · Cable Test")
        #expect(stage.steps == [.notify, .startPair, .cancel])
        try stage.expectOneAlert()
    }

    @Test func theAlertNamesNothingWhenEverySetIsTicked() async throws {
        try await stage.showRestPair()
        stage.set2.completedAt = .now
        stage.walk.completedAt = .now
        try stage.ctx.save()
        await stage.settle()
        let pair = try #require(presenter.shown?.pair)
        #expect(pair.after.message == .allDone)
        #expect(pair.alertBody == "Rest over")
        try stage.expectOneAlert()
    }

    /// A pair needs at least 5 seconds.
    @Test(arguments: [(5, true), (4, false)])
    func aShortRestKeepsTheNotification(secondsLeft: Double, getsPair: Bool) throws {
        try stage.tick(stage.set1)
        let end = try #require(stage.rest.timer?.endsAt)
        stage.refresh(at: end.addingTimeInterval(-secondsLeft))
        #expect((presenter.shown?.pair != nil) == getsPair)
        #expect(stage.steps == (getsPair ? [.notify, .startPair, .cancel] : [.notify, .update]))
        try stage.expectOneAlert()
    }

    /// With under 5 seconds left no new pair can be started, so the alert that is set stays, with its old numbers.
    /// The end corrects them.
    @Test(arguments: [true, false], [true, false])
    func anEditJustBeforeTheEndKeepsThePair(isWalking: Bool, isAppInForeground: Bool) async throws {
        if isWalking { try await stage.showWalkPair() } else { try await stage.showRestPair() }
        let old = try #require(presenter.shown)
        let end = try #require(old.pair).endsAt
        presenter.isAppInForeground = isAppInForeground

        // Not followed by `settle`: that refresh would come at the real time, long before the end.
        if isWalking { stage.walk.speedKmh = 6 } else { stage.set2.weightKg = 50 }
        stage.refresh(at: end.addingTimeInterval(-4))
        #expect(stage.steps.isEmpty)
        #expect(presenter.shown == old)
        try stage.expectOneAlert()

        stage.refresh(at: end)
        // A walk's "Walk done" card doesn't show the speed.
        #expect(stage.steps == (isWalking ? [] : [.update]))
        stage.expectNoAlert(after: end)
    }

    /// −15 with little time left: the old pair would announce the wrong moment.
    @Test func aChangedEndJustBeforeTheEndRemovesThePair() async throws {
        try await stage.showRestPair()
        let old = try #require(stage.rest.timer)
        stage.rest.replace(with: RestTimer(
            setID: old.setID, startedAt: old.startedAt, seconds: 80, nextLabel: old.nextLabel
        ))
        let end = try #require(stage.rest.timer?.endsAt)
        stage.refresh(at: end.addingTimeInterval(-4))
        #expect(stage.steps == [.notify, .endAll, .start])
        #expect(presenter.shown?.pair == nil)
        try stage.expectOneAlert()
    }

    /// The left side has no rest after it, so the rest runs on. The alert and its card must say the same.
    @Test func aTickWithoutARestKeepsRestOverOnTheCard() async throws {
        try await stage.showRestPair()
        try WorkoutSession.tick(stage.set2, at: .now, in: stage.ctx)
        await stage.settle()
        let pair = try #require(presenter.shown?.pair)
        #expect(pair.alertTitle == "Rest over")
        #expect(pair.after.heading == "Rest over")
        try stage.expectOneAlert()
        stage.forgetSteps()

        stage.refresh(at: pair.endsAt)
        #expect(stage.steps.isEmpty)
        stage.expectNoAlert(after: pair.endsAt)
    }

    @Test(arguments: Obstacle.allCases)
    func withoutAPairTheNotificationStays(_ obstacle: Obstacle) async throws {
        switch obstacle {
        case .turnedOff: presenter.isAllowed = false
        case .pairFails: presenter.startPairFails = true
        case .inTheBackground: presenter.isAppInForeground = false
        }
        try stage.tick(stage.set1)
        await stage.settle()
        #expect(presenter.shown?.pair == nil)
        // The normal card from before the rest takes the change.
        #expect(presenter.shown?.card.rest?.endsAt == stage.rest.timer?.endsAt)
        #expect(stage.steps.last == .update)
        try stage.expectOneAlert()
    }

    /// The failed pair doesn't stop the normal card, and neither is tried again until the app is active.
    @Test(arguments: [false, true])
    func aFailedPairStillGetsOneNormalCard(startFails: Bool) async throws {
        presenter.shown = nil
        presenter.startPairFails = true
        presenter.startFails = startFails
        try stage.tick(stage.set1)
        await stage.settle()
        #expect(stage.steps == [.notify, .startPair, .start])
        #expect((presenter.shown == nil) == startFails)
        try stage.expectOneAlert()

        stage.rest.adjust(by: 15)
        await stage.settle()
        #expect(stage.steps == [.notify, .startPair, .start, .notify] + (startFails ? [] : [.update]))
        try stage.expectOneAlert()

        presenter.startPairFails = false
        stage.controller.appBecameActive()
        #expect(presenter.shown?.pair != nil)
        try stage.expectOneAlert()
    }

    @Test func aFailedNewPairLeavesOneNormalCard() async throws {
        try await stage.showRestPair()
        presenter.startPairFails = true
        stage.rest.adjust(by: 15)
        await stage.settle()
        #expect(stage.steps == [.notify, .startPair, .endAll, .start])
        #expect(presenter.shown?.pair == nil)
        #expect(presenter.shown?.card.rest?.endsAt == stage.rest.timer?.endsAt)
        try stage.expectOneAlert()
    }

    // MARK: - In the background

    @Test(arguments: Change.allCases)
    func aChangeInTheBackgroundRemovesThePair(_ change: Change) async throws {
        try await stage.showRestPair()
        presenter.isAppInForeground = false

        try apply(change)
        await stage.settle()
        #expect(stage.steps == [.notify, .endAll])
        #expect(presenter.shown == nil)
        try stage.expectOneAlert()
    }

    @Test func aRestStartedInTheBackgroundGetsItsPairWhenActive() async throws {
        presenter.isAppInForeground = false
        try stage.tick(stage.set1)
        await stage.settle()
        #expect(presenter.shown?.pair == nil)
        try stage.expectOneAlert()

        presenter.isAppInForeground = true
        stage.controller.appBecameActive()
        #expect(stage.steps == [.notify, .update, .startPair, .cancel])
        try stage.expectOneAlert()
    }

    // MARK: - Skip and the end

    /// The card's button may start a card although the app is in the background.
    @Test(arguments: [true, false])
    func skipLeavesOnePlainCard(isAppInForeground: Bool) async throws {
        try await stage.showRestPair()
        presenter.isAppInForeground = isAppInForeground
        await stage.controller.skipRest()
        #expect(stage.steps == [.cancel, .endAll, .start])
        #expect(presenter.shown == ShownWorkoutCard(
            workoutID: stage.workout.id, card: WorkoutCard(message: set2Message, rest: nil)
        ))
        #expect(presenter.callCountWhenWaited == presenter.calls.count)
        stage.expectNoAlert()
    }

    /// Only the button may: skipped from the Watch, the phone in the background gets no card.
    @Test func skipFromTheWatchOnlyRemovesThePair() async throws {
        try await stage.showRestPair()
        presenter.isAppInForeground = false
        stage.rest.skip()
        await stage.settle()
        #expect(stage.steps == [.cancel, .endAll])
        stage.expectNoAlert()
    }

    @Test func atTheEndThePairIsTheNormalCard() async throws {
        try await stage.showRestPair()
        let end = try #require(stage.rest.timer?.endsAt)
        stage.refresh(at: end)
        // Also no notification, though the real clock hasn't reached the end yet.
        #expect(stage.steps.isEmpty)
        stage.expectNoAlert(after: end)

        stage.set2.weightKg = 47.5
        try stage.ctx.save()
        stage.refresh(at: end.addingTimeInterval(1))
        #expect(presenter.calls == [.update(WorkoutCard(
            message: .next(values: "47.5 kg × 8", label: "Set 2 · Cable Test"), rest: nil, heading: "Rest over"
        ))])
        stage.expectNoAlert(after: end)
    }

    @Test(arguments: Ending.allCases, [true, false])
    func theEndOfTheWorkoutRemovesEverything(_ ending: Ending, isWalking: Bool) async throws {
        if isWalking { try await stage.showWalkPair() } else { try await stage.showRestPair() }
        stage.rest.skip()
        switch ending {
        case .finished:
            // Something must be ticked to finish.
            if isWalking { try WorkoutSession.tick(stage.set1, at: .now, in: stage.ctx) }
            try WorkoutSession.finish(stage.workout, at: .now, in: stage.ctx)
        case .discarded: try WorkoutSession.discard(stage.workout, in: stage.ctx)
        }
        await stage.settle()
        #expect(presenter.calls == [.endAll])
        #expect(presenter.shown == nil)
        stage.expectNoAlert()
    }

    /// "Finish … and start …" stops the countdowns only once the finish has worked, in the same turn.
    @Test(arguments: [true, false])
    func finishingBeforeStoppingLeavesNoAlert(isWalking: Bool) async throws {
        if isWalking { try await stage.showWalkPair() } else { try await stage.showRestPair() }
        if isWalking { try WorkoutSession.tick(stage.set1, at: .now, in: stage.ctx) }
        #expect(try WorkoutSession.finishOrDiscard(stage.workout, at: .now, in: stage.ctx))
        stage.rest.skip()
        stage.cardio.stop()
        let next = try WorkoutSession.startEmpty(at: .now, in: stage.ctx)
        await stage.settle()
        #expect(presenter.shown?.workoutID == next.id)
        #expect(presenter.shown?.pair == nil)
        stage.expectNoAlert()
    }

    // MARK: - Relaunch

    @Test(arguments: [true, false])
    func aMatchingPairIsKeptAfterARelaunch(isWalking: Bool) async throws {
        if isWalking { try await stage.showWalkPair() } else { try await stage.showRestPair() }
        stage.relaunch()
        #expect(presenter.calls.isEmpty)
        try stage.expectOneAlert()
    }

    /// Killed between starting the pair and cancelling the notification: the launch puts it right.
    @Test func aRelaunchLeavesOneOfTwoAlerts() async throws {
        try await stage.showRestPair()
        stage.notifications.schedule(after: 80, title: "Rest over", body: "")
        stage.relaunch()
        #expect(stage.steps == [.notify, .cancel])
        try stage.expectOneAlert()
    }

    /// Killed after the rest or the next set changed, before the card followed.
    @Test(arguments: Change.allCases, [true, false])
    func anotherPairIsReplacedAfterARelaunch(_ change: Change, isAppInForeground: Bool) async throws {
        try await stage.showRestPair()
        let old = try #require(presenter.shown)
        try apply(change)
        await stage.settle()
        stage.notifications.cancel()
        presenter.shown = old
        presenter.isAppInForeground = isAppInForeground
        stage.forgetSteps()

        stage.relaunch()
        #expect(stage.steps == (isAppInForeground ? [.notify, .startPair, .cancel] : [.notify, .endAll]))
        #expect(alertCountIsOneForTheRest())
    }

    /// `expectOneAlert` without its look at the past, which this test set up with the alert missing.
    private func alertCountIsOneForTheRest() -> Bool {
        guard let end = stage.rest.timer?.endsAt else { return false }
        let times = stage.alertTimes(after: .now)
        return times.count == 1 && abs(times[0].timeIntervalSince(end)) < 5
    }

    @Test func aRestThatRanOutWhileClosedRebuildsNothing() throws {
        try WorkoutSession.tick(stage.set1, at: .now.addingTimeInterval(-100), in: stage.ctx)
        stage.rest.replace(with: RestTimer(
            setID: stage.set1.id, startedAt: .now.addingTimeInterval(-100), seconds: 90, nextLabel: ""
        ))
        let timer = try #require(stage.rest.timer)
        let pair = CardPair(
            counting: WorkoutCard(
                message: set2Message, rest: WorkoutCard.Rest(startedAt: timer.startedAt, endsAt: timer.endsAt)
            ),
            after: WorkoutCard(message: set2Message, rest: nil, heading: "Rest over"),
            endsAt: timer.endsAt, alertTitle: "Rest over", alertBody: ""
        )
        presenter.shown = ShownWorkoutCard(workoutID: stage.workout.id, card: pair.counting, pair: pair)
        stage.forgetSteps()

        stage.relaunch()
        #expect(stage.steps.isEmpty)
        stage.expectNoAlert()
    }

    // MARK: - Cards that disappear

    @Test func aSwipedAwayCountingCardComesBackInTheForeground() async throws {
        try await stage.showRestPair()
        hideCountingCard()
        stage.controller.cardWasDismissed()
        #expect(stage.steps == [.notify, .startPair, .cancel])
        #expect(presenter.shown?.isCountingVisible == true)
        try stage.expectOneAlert()
    }

    @Test func aSwipedAwayCountingCardLeavesTheAlertInTheBackground() async throws {
        try await stage.showRestPair()
        presenter.isAppInForeground = false
        hideCountingCard()
        stage.controller.cardWasDismissed()
        #expect(stage.steps.isEmpty)
        try stage.expectOneAlert()
    }

    /// With too little time for a new pair, the alert that is set is worth more than the countdown.
    @Test func aCountingCardSwipedAwayJustBeforeTheEndStaysAway() async throws {
        try await stage.showRestPair()
        hideCountingCard()
        let end = try #require(stage.rest.timer?.endsAt)
        stage.refresh(at: end.addingTimeInterval(-3))
        #expect(stage.steps.isEmpty)
        try stage.expectOneAlert()
    }

    private func hideCountingCard() {
        presenter.shown = presenter.shown.map {
            ShownWorkoutCard(workoutID: $0.workoutID, card: $0.card, pair: $0.pair, isCountingVisible: false)
        }
    }

    @Test(arguments: [true, false])
    func aLostScheduledCardBringsTheNotificationBack(isAppInForeground: Bool) async throws {
        try await stage.showRestPair()
        presenter.isAppInForeground = isAppInForeground
        presenter.shown = nil
        stage.controller.cardWasDismissed()
        #expect(stage.steps == (isAppInForeground ? [.notify, .startPair, .cancel] : [.notify]))
        try stage.expectOneAlert()
    }

    // MARK: - The Watch

    private func watchRest() -> RestTimer {
        RestTimer(setID: stage.set1.id, startedAt: .now, seconds: 90, nextLabel: "", owner: .watch)
    }

    @Test func aRestTheWatchAnnouncesGetsOneCard() async throws {
        stage.rest.replace(with: watchRest())
        await stage.settle()
        #expect(stage.steps == [.update])
        #expect(presenter.shown?.card.rest?.endsAt == stage.rest.timer?.endsAt)
        stage.expectNoAlert()

        stage.relaunch()
        stage.controller.refresh()
        #expect(stage.steps == [.update])
        stage.expectNoAlert()
    }

    /// Two alerts are better than none, so the phone's stays.
    @Test func thePairStaysWhenTheWatchComesIntoReach() async throws {
        stage.rest.isWatchReachable = { false }
        stage.rest.replace(with: watchRest())
        stage.rest.adjust(by: 15)
        await stage.settle()
        #expect(presenter.shown?.pair != nil)
        try stage.expectOneAlert()
        stage.forgetSteps()

        stage.rest.isWatchReachable = { true }
        stage.rest.watchBecameReachable()
        stage.controller.refresh()
        #expect(presenter.calls.isEmpty)
        #expect(stage.steps.contains(.notify) == false)
        try stage.expectOneAlert()
    }

    /// Decided: a new pair can't be started for a rest the Watch announces, so the old one stays with its old
    /// numbers, in the foreground too. The end corrects them.
    @Test func thePairKeepsOldNumbersOnceTheWatchIsInReach() async throws {
        stage.rest.isWatchReachable = { false }
        stage.rest.replace(with: watchRest())
        stage.rest.adjust(by: 15)
        await stage.settle()
        let old = try #require(presenter.shown)
        try #require(old.pair != nil)
        stage.rest.isWatchReachable = { true }
        stage.rest.watchBecameReachable()
        stage.forgetSteps()

        stage.set1.weightKg = 42.5
        try stage.ctx.save()
        await stage.settle()
        #expect(stage.steps.isEmpty)
        #expect(presenter.shown == old)
        try stage.expectOneAlert()

        stage.refresh(at: try #require(stage.rest.timer?.endsAt))
        #expect(stage.steps == [.update])
        #expect(presenter.shown?.card.message == .next(values: "42.5 kg × 10", label: "Set 1 · Cable Test"))
    }

    @Test func nothingIsScheduledAfterTheWatchComesIntoReach() async throws {
        presenter.isAppInForeground = false
        stage.rest.isWatchReachable = { false }
        stage.rest.replace(with: watchRest())
        stage.rest.adjust(by: 15)
        await stage.settle()
        try stage.expectOneAlert()

        stage.rest.isWatchReachable = { true }
        stage.rest.watchBecameReachable()
        stage.forgetSteps()
        stage.controller.refresh()
        #expect(stage.steps.isEmpty)
        stage.expectNoAlert()
    }

    // MARK: - A walk

    @Test func aWalkGetsAPair() async throws {
        stage.cardio.start(stage.walk, at: .now)
        await stage.settle()
        // Starting the walk ends any rest first.
        #expect(stage.steps == [.cancel, .notify, .startPair, .cancel])
        let pair = try #require(presenter.shown?.pair)
        #expect(pair.counting.isCardio == true)
        #expect(pair.after.heading == "Walk done")
        #expect(pair.endsAt == stage.cardio.countdown?.endsAt)
        #expect(pair.alertTitle == "Walk done")
        #expect(pair.alertBody == "15 min · Treadmill Walk")
        try stage.expectOneAlert()
    }

    @Test func atTheEndOfAWalkNothingIsLeftToDo() async throws {
        try await stage.showWalkPair()
        let end = try #require(stage.cardio.countdown?.endsAt)
        stage.refresh(at: end)
        #expect(stage.steps.isEmpty)
        stage.expectNoAlert(after: end)
    }

    /// The card stays on the walk, so a rest from the Watch that the phone must announce keeps its notification.
    @Test func aRestDuringAWalkKeepsItsNotification() async throws {
        try await stage.showWalkPair()
        stage.rest.isWatchReachable = { false }
        stage.rest.replace(with: watchRest())
        stage.rest.adjust(by: 15)
        await stage.settle()
        #expect(presenter.calls.isEmpty)
        #expect(presenter.shown?.pair?.alertTitle == "Walk done")
        #expect(stage.notifications.pendingAt != nil)
        #expect(stage.cardioNotifications.pendingAt == nil)

        // The rest ends first. The walk's pair is still right.
        let restEnd = try #require(stage.rest.timer?.endsAt)
        stage.refresh(at: restEnd)
        #expect(presenter.shown?.pair?.endsAt == stage.cardio.countdown?.endsAt)
        #expect(stage.notifications.pendingAt != nil)
        #expect(stage.silentSteps.isEmpty)
    }
}
