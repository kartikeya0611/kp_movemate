import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

/// A way the row being counted can stop waiting for its tick.
enum CardioRowChange: CaseIterable {
    case ticked, rowDeleted, exerciseRemoved, exerciseReplaced, workoutFinished, workoutMarkedFinished, workoutDiscarded
}

@MainActor
struct CardioControllerTests {
    private let defaults = InMemoryDefaults()
    private let notifications = FakeNotifications()
    private let restNotifications = FakeNotifications()
    private let rest: RestController
    private let cardio: CardioController
    private let context: ModelContext
    private let workout: Workout
    /// The walk's only row: 15 minutes, unticked.
    private let walk: WorkoutSet

    init() throws {
        rest = RestController(defaults: defaults, notifications: restNotifications)
        cardio = CardioController(defaults: defaults, notifications: notifications, rest: rest)
        context = try makeContext()
        workout = try WorkoutSession.startEmpty(at: .now, in: context)
        let exercise = makeExercise("Treadmill Walk", muscles: ["cardio"], in: context)
        let item = try WorkoutSession.addExercise(exercise, to: workout, in: context)
        walk = try #require(item.sortedSets.first)
        walk.durationMinutes = 15
        try context.save()
    }

    /// A second controller on the same settings, like the app after a relaunch.
    private func relaunched(at date: Date) -> CardioController {
        let second = CardioController(defaults: defaults, notifications: notifications, rest: rest)
        second.restore(at: date)
        return second
    }

    /// A second cardio row, in another exercise of the same workout: 10 minutes, unticked.
    private func addSecondWalk() throws -> WorkoutSet {
        let exercise = makeExercise("Outdoor Walk", muscles: ["cardio"], in: context)
        let item = try WorkoutSession.addExercise(exercise, to: workout, in: context)
        let second = try #require(item.sortedSets.first)
        second.durationMinutes = 10
        try context.save()
        return second
    }

    /// The rows Finish would ask about, in order.
    private func askedAbout(by controller: CardioController) -> [UUID] {
        controller.unlogged(in: workout).map(\.setID)
    }

    // MARK: - Starting and stopping

    @Test func startSchedulesOneNotificationAtTheEnd() throws {
        cardio.start(walk, at: .now)

        let countdown = try #require(cardio.countdown)
        #expect(countdown.setID == walk.id)
        #expect(countdown.minutes == 15)
        #expect(cardio.isRunning(at: .now))
        #expect(cardio.ended == nil)
        #expect(notifications.scheduleCount == 1)
        #expect(notifications.permissionCount == 1)
        #expect(notifications.title == "Walk done")
        #expect(notifications.body == "15 min · Treadmill Walk")
        let pendingAt = try #require(notifications.pendingAt)
        #expect(abs(pendingAt.timeIntervalSince(countdown.endsAt)) < 1)
    }

    @Test(arguments: [nil, 0, 241] as [Double?])
    func startNeedsMinutes(minutes: Double?) {
        walk.durationMinutes = minutes
        rest.start(seconds: 90, setID: UUID(), label: "")
        cardio.start(walk, at: .now)

        #expect(cardio.countdown == nil)
        #expect(notifications.scheduleCount == 0)
        #expect(rest.timer != nil)
    }

    @Test func startEndsARunningRest() {
        rest.start(seconds: 90, setID: UUID(), label: "")
        cardio.start(walk, at: .now)

        #expect(rest.timer == nil)
        #expect(restNotifications.pendingAt == nil)
        #expect(restNotifications.cancelCount == 1)
    }

    @Test func stopCancelsAndForgets() {
        cardio.start(walk, at: .now)
        cardio.stop()

        #expect(cardio.countdown == nil)
        #expect(cardio.ended == nil)
        #expect(notifications.pendingAt == nil)
        #expect(notifications.cancelCount == 1)
        let second = relaunched(at: .now)
        #expect(second.countdown == nil)
        #expect(second.ended == nil)
    }

    @Test func listenersHearOfEveryChange() {
        var count = 0
        cardio.addChangeListener { count += 1 }
        let start = Date.now
        cardio.start(walk, at: start)
        cardio.clearEnded(at: start + 900)
        cardio.stop()
        #expect(count == 3)
    }

    // MARK: - Relaunch and running out

    @Test func aRunningCountdownIsRestored() throws {
        cardio.start(walk, at: .now)
        let end = try #require(cardio.countdown).endsAt

        let second = relaunched(at: .now)
        #expect(second.countdown?.endsAt == end)
        #expect(second.ended == nil)
    }

    @Test func oneThatRanOutWhileClosedIsRestoredAsEnded() {
        let start = Date.now
        cardio.start(walk, at: start)

        let second = relaunched(at: start + 1000)
        #expect(second.countdown == nil)
        #expect(second.ended?.setID == walk.id)
        // And it stays ended at the next launch.
        #expect(relaunched(at: start + 2000).ended?.setID == walk.id)
        #expect(notifications.cancelCount == 0)
    }

    @Test func clearEndedKeepsTheNotification() {
        let start = Date.now
        cardio.start(walk, at: start)

        cardio.clearEnded(at: start + 899)
        #expect(cardio.countdown != nil)

        cardio.clearEnded(at: start + 900)
        #expect(cardio.countdown == nil)
        #expect(cardio.ended?.setID == walk.id)
        #expect(notifications.pendingAt != nil)
        #expect(notifications.cancelCount == 0)
        #expect(relaunched(at: start + 901).ended?.setID == walk.id)
    }

    // MARK: - A card taking over the alert

    /// Whether the notification is due at the end of the countdown.
    private func isScheduledAtTheEnd(of controller: CardioController) throws -> Bool {
        let end = try #require(controller.countdown).endsAt
        guard let pendingAt = notifications.pendingAt else { return false }
        return abs(pendingAt.timeIntervalSince(end)) < 1
    }

    @Test func theCardTakingOverCancelsTheNotification() throws {
        cardio.start(walk, at: .now)
        #expect(cardio.phoneAnnouncesAt == cardio.countdown?.endsAt)
        #expect(cardio.alertTitle == "Walk done")
        #expect(cardio.alertBody == "15 min · Treadmill Walk")

        cardio.cardTookOver()
        cardio.cardTookOver()
        #expect(notifications.pendingAt == nil)
        #expect(notifications.cancelCount == 1)

        cardio.cardGaveBack()
        cardio.cardGaveBack()
        #expect(try isScheduledAtTheEnd(of: cardio))
        #expect(notifications.scheduleCount == 2)
    }

    @Test func givingBackAfterStopSchedulesNothing() {
        cardio.start(walk, at: .now)
        cardio.cardTookOver()
        cardio.stop()
        cardio.cardGaveBack()
        #expect(cardio.phoneAnnouncesAt == nil)
        #expect(notifications.pendingAt == nil)
        #expect(notifications.scheduleCount == 1)
    }

    @Test func aCountdownThatRanOutIsNeitherCancelledNorScheduled() {
        cardio.start(walk, at: .now - 1000)
        let cancelCount = notifications.cancelCount
        #expect(cardio.phoneAnnouncesAt == nil)
        cardio.cardTookOver()
        cardio.cardGaveBack()
        #expect(notifications.cancelCount == cancelCount)
        #expect(notifications.scheduleCount == 0)
    }

    /// The next countdown's alert is the notification's until a card takes it over, however the last one ended.
    @Test func clearingAnEndedCountdownForgetsTheCard() {
        cardio.start(walk, at: .now)
        cardio.cardTookOver()
        cardio.clearEnded(at: .now + 901)
        #expect(cardio.isCardAnnouncing == false)
    }

    @Test func afterRestoreTheFirstGiveBackSchedules() throws {
        cardio.start(walk, at: .now)
        let second = relaunched(at: .now)
        second.cardGaveBack()
        second.cardGaveBack()
        #expect(try isScheduledAtTheEnd(of: second))
        #expect(notifications.scheduleCount == 2)
    }

    @Test func latestIsTheRunningOrEndedCountdown() {
        let start = Date.now
        #expect(cardio.latest == nil)
        cardio.start(walk, at: start)
        #expect(cardio.latest == cardio.countdown)
        cardio.clearEnded(at: start + 900)
        #expect(cardio.latest == cardio.ended)
        #expect(cardio.latest?.setID == walk.id)
    }

    // MARK: - Following the workout

    private func apply(_ change: CardioRowChange) throws {
        let item = try #require(walk.workoutExercise)
        switch change {
        case .ticked:
            try WorkoutSession.tick(walk, at: .now, in: context)
        case .rowDeleted:
            try WorkoutSession.deleteSet(walk, in: context)
        case .exerciseRemoved:
            try WorkoutSession.remove(item, in: context)
        case .exerciseReplaced:
            try WorkoutSession.replaceExercise(item, with: makeExercise("Bike", muscles: ["cardio"], in: context), in: context)
        case .workoutFinished:
            // Finishing needs a ticked set, and drops the unticked walk.
            let press = try WorkoutSession.addExercise(makeExercise("Press", in: context), to: workout, in: context)
            try tickFilled(try #require(press.sortedSets.first), at: .now, in: context)
            try WorkoutSession.finish(workout, at: .now, in: context)
        case .workoutMarkedFinished:
            workout.finishedAt = .now
            try context.save()
        case .workoutDiscarded:
            try WorkoutSession.discard(workout, in: context)
        }
    }

    @Test(arguments: CardioRowChange.allCases)
    func aSaveThatEndsTheRowEndsTheCountdown(change: CardioRowChange) throws {
        cardio.follow(context)
        cardio.start(walk, at: .now)

        try apply(change)

        #expect(cardio.countdown == nil)
        #expect(cardio.ended == nil)
        #expect(notifications.pendingAt == nil)
        #expect(notifications.cancelCount == 1)
    }

    @Test func aSaveEndsAnEndedCountdownToo() throws {
        cardio.follow(context)
        let start = Date.now
        cardio.start(walk, at: start)
        cardio.clearEnded(at: start + 900)

        try WorkoutSession.discard(workout, in: context)

        #expect(cardio.ended == nil)
        #expect(relaunched(at: start + 901).ended == nil)
    }

    /// As `WorkoutCardControllerTests.aFreedCardIgnoresSavesOffTheMainActor`. Failing means that the whole test run crashes.
    @Test func aFreedControllerIgnoresSavesOffTheMainActor() async throws {
        nonisolated(unsafe) let context = context
        weak var freed: CardioController?
        do {
            let controller = CardioController(defaults: defaults, notifications: notifications, rest: rest)
            controller.follow(self.context)
            freed = controller
        }
        try #require(freed == nil)

        await Task.detached {
            NotificationCenter.default.post(name: ModelContext.didSave, object: context)
        }.value
    }

    /// Two walks that ran out. The alert of the second is due, so its notification must not be touched any more.
    private func endTwoWalks() throws -> WorkoutSet {
        let second = try addSecondWalk()
        cardio.follow(context)
        let start = Date.now
        cardio.start(walk, at: start)
        cardio.start(second, at: start + 900)
        cardio.clearEnded(at: start + 1500)
        try #require(cardio.countdown == nil)
        try #require(cardio.unticked.map(\.setID) == [walk.id, second.id])
        try #require(notifications.pendingAt != nil)
        return second
    }

    @Test(arguments: [true, false])
    func forgettingAnEarlierWalkKeepsTheDueAlertOfTheLast(isTicked: Bool) throws {
        let second = try endTwoWalks()
        let cancels = notifications.cancelCount

        if isTicked {
            try WorkoutSession.tick(walk, at: .now, in: context)
        } else {
            context.delete(walk)
            try context.save()
        }

        #expect(cardio.unticked.map(\.setID) == [second.id])
        #expect(notifications.pendingAt != nil)
        #expect(notifications.cancelCount == cancels)
    }

    @Test(arguments: [CardioRowChange.workoutFinished, .workoutDiscarded])
    func endingTheWorkoutCancelsTheDueAlertToo(change: CardioRowChange) throws {
        _ = try endTwoWalks()

        try apply(change)

        #expect(cardio.unticked.isEmpty)
        #expect(notifications.pendingAt == nil)
    }

    @Test func followSettlesAtOnce() throws {
        cardio.start(walk, at: .now)
        try WorkoutSession.tick(walk, at: .now, in: context)
        #expect(cardio.countdown != nil)

        cardio.follow(context)
        #expect(cardio.countdown == nil)
        #expect(notifications.pendingAt == nil)
    }

    @Test func aSaveThatChangesOnlySpeedLeavesTheCountdown() throws {
        cardio.follow(context)
        cardio.start(walk, at: .now)

        walk.speedKmh = 5
        try context.save()

        #expect(cardio.countdown?.setID == walk.id)
        #expect(notifications.pendingAt != nil)
        #expect(notifications.cancelCount == 0)
    }

    // MARK: - Finished walks that wait for their tick

    @Test func anEndedWalkIsStillAskedAboutAfterTheNextOne() throws {
        cardio.follow(context)
        let start = Date.now
        let second = try addSecondWalk()
        cardio.start(walk, at: start)
        cardio.clearEnded(at: start + 900)

        cardio.start(second, at: start + 1000)
        #expect(askedAbout(by: cardio) == [walk.id, second.id])
        #expect(askedAbout(by: relaunched(at: start + 1001)) == [walk.id, second.id])

        cardio.cancel()
        #expect(cardio.countdown == nil)
        #expect(askedAbout(by: cardio) == [walk.id])
        #expect(askedAbout(by: relaunched(at: start + 1002)) == [walk.id])
    }

    @Test func bothEndedWalksAreAskedAbout() throws {
        cardio.follow(context)
        let start = Date.now
        let second = try addSecondWalk()
        cardio.start(walk, at: start)
        cardio.clearEnded(at: start + 900)
        cardio.start(second, at: start + 1000)
        cardio.clearEnded(at: start + 1600)

        #expect(askedAbout(by: cardio) == [walk.id, second.id])
        #expect(cardio.latest?.setID == second.id, "the card shows the latest one")
        #expect(cardio.minutesToLog(for: walk, at: start + 1700) == 15)
        #expect(cardio.minutesToLog(for: second, at: start + 1700) == 10)
        #expect(askedAbout(by: relaunched(at: start + 1700)) == [walk.id, second.id])

        try WorkoutSession.tick(second, at: start + 1800, in: context)
        #expect(askedAbout(by: cardio) == [walk.id])
        try WorkoutSession.deleteSet(walk, in: context)
        #expect(cardio.latest == nil)
        #expect(relaunched(at: start + 1900).latest == nil)
    }

    /// The second one ran out while the app was closed.
    @Test func aRelaunchAfterTheSecondEndKeepsBoth() throws {
        let start = Date.now
        let second = try addSecondWalk()
        cardio.start(walk, at: start)
        cardio.clearEnded(at: start + 900)
        cardio.start(second, at: start + 1000)

        #expect(askedAbout(by: relaunched(at: start + 5000)) == [walk.id, second.id])
        #expect(askedAbout(by: relaunched(at: start + 6000)) == [walk.id, second.id])
    }

    /// Nothing has cleared the first one yet when the second starts.
    @Test func startingKeepsAWalkThatHasJustRunOut() throws {
        let start = Date.now
        let second = try addSecondWalk()
        cardio.start(walk, at: start)
        cardio.start(second, at: start + 901)
        #expect(cardio.countdown?.setID == second.id)
        #expect(askedAbout(by: cardio) == [walk.id, second.id])
    }

    @Test func anEndedWalkCannotBeStartedAgainUntilItWasTicked() throws {
        cardio.follow(context)
        let start = Date.now
        cardio.start(walk, at: start)
        cardio.clearEnded(at: start + 900)
        #expect(cardio.hasEnded(walk))
        cardio.start(walk, at: start + 1000)
        #expect(cardio.countdown == nil)
        #expect(askedAbout(by: cardio) == [walk.id])

        try WorkoutSession.tick(walk, at: start + 1100, in: context)
        try WorkoutSession.untick(walk, in: context)
        #expect(askedAbout(by: cardio).isEmpty)
        #expect(!cardio.hasEnded(walk))
        cardio.start(walk, at: .now)
        #expect(cardio.countdown?.setID == walk.id)
    }

    /// Ticking the finished walk must not take the running one's alert away.
    @Test func tickingAnEndedWalkLeavesTheRunningOnesAlert() throws {
        cardio.follow(context)
        let second = try addSecondWalk()
        cardio.start(walk, at: .now - 1000)
        cardio.start(second, at: .now)
        let cancelCount = notifications.cancelCount

        try WorkoutSession.tick(walk, at: .now, in: context)
        #expect(askedAbout(by: cardio) == [second.id])
        #expect(cardio.isRunning(at: .now))
        #expect(try isScheduledAtTheEnd(of: cardio))
        #expect(notifications.cancelCount == cancelCount)
    }

    @Test func stopForgetsEveryWalk() throws {
        let start = Date.now
        let second = try addSecondWalk()
        cardio.start(walk, at: start)
        cardio.clearEnded(at: start + 900)
        cardio.start(second, at: start + 1000)
        cardio.stop()
        #expect(cardio.latest == nil)
        #expect(notifications.pendingAt == nil)
        #expect(relaunched(at: start + 1001).latest == nil)
    }

    /// The first builds of this slice saved one countdown, not a list.
    @Test func anOlderSavedStateIsNoCrash() throws {
        let old = CardioCountdown(setID: walk.id, startedAt: .now - 1000, minutes: 15, exerciseName: "Treadmill Walk")
        defaults.set(try JSONEncoder().encode(old), forKey: "endedCardio")
        #expect(relaunched(at: .now).latest == nil)
    }

    // MARK: - Logging

    @Test func minutesToLog() {
        let start = Date.now
        #expect(cardio.minutesToLog(for: walk, at: start) == nil)
        cardio.start(walk, at: start)

        #expect(cardio.minutesToLog(for: walk, at: start + 640) == 11)
        #expect(cardio.minutesToLog(for: walk, at: start + 900) == 15)
        cardio.clearEnded(at: start + 900)
        #expect(cardio.minutesToLog(for: walk, at: start + 1000) == 15)
        walk.durationMinutes = 20
        #expect(cardio.minutesToLog(for: walk, at: start + 1000) == 20)
        walk.durationMinutes = nil
        #expect(cardio.minutesToLog(for: walk, at: start + 1000) == 15)
    }

    @Test func unloggedIsTheWaitingRowOfThisWorkout() throws {
        let other = Workout(planDay: nil, title: "Other", startedAt: .now, source: .app)
        context.insert(other)
        let start = Date.now
        #expect(cardio.unlogged(in: workout).isEmpty)

        cardio.start(walk, at: start)
        #expect(askedAbout(by: cardio) == [walk.id])
        #expect(cardio.unlogged(in: other).isEmpty)
        cardio.clearEnded(at: start + 900)
        #expect(askedAbout(by: cardio) == [walk.id])

        try WorkoutSession.tick(walk, at: .now, in: context)
        #expect(cardio.unlogged(in: workout).isEmpty)
    }

    @Test func unloggedIsNilAfterStop() {
        cardio.start(walk, at: .now)
        cardio.stop()
        #expect(cardio.unlogged(in: workout).isEmpty)
    }

    @Test func tickCardioLogsTheMinutesAndStartsNothing() throws {
        let date = Date.now
        try WorkoutSession.tickCardio(walk, minutes: 11, at: date, in: context)

        #expect(walk.durationMinutes == 11)
        #expect(walk.completedAt == date)
        // No rest or countdown saved behind it: the tick itself is all there is to save.
        #expect(!context.hasChanges)
    }

    @Test func tickCardioLeavesARowItCannotTickAsItWas() throws {
        let item = try WorkoutSession.addExercise(makeExercise("Press", in: context), to: workout, in: context)
        let press = try #require(item.sortedSets.first)

        #expect(throws: WorkoutSessionError.missingValues) {
            try WorkoutSession.tickCardio(press, minutes: 11, at: .now, in: context)
        }
        #expect(press.durationMinutes == nil)
        #expect(press.completedAt == nil)
    }

    // MARK: - Logging on the way to Finish

    @Test func loggingWhileRunningTicksNowAndStops() throws {
        let start = Date.now
        cardio.start(walk, at: start)
        let running = try #require(cardio.countdown)

        try cardio.log(running, in: workout, minutes: 11, at: start + 640, context: context)

        #expect(walk.durationMinutes == 11)
        #expect(walk.completedAt == start + 640)
        #expect(cardio.latest == nil)
        #expect(notifications.pendingAt == nil)
    }

    /// A walk that ended yesterday at 20:15, logged and finished today at 09:00, belongs to yesterday.
    @Test func aWalkLoggedTheNextDayEndsTheWorkoutWhenItEnded() throws {
        cardio.follow(context)
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let walkEnd = start + 900
        let nextMorning = walkEnd + 12.75 * 3600
        workout.startedAt = start
        cardio.start(walk, at: start)
        cardio.clearEnded(at: walkEnd)
        let ended = try #require(cardio.ended)

        try cardio.log(ended, in: workout, minutes: 15, at: nextMorning, context: context)
        try WorkoutSession.finish(workout, at: nextMorning, in: context)

        #expect(walk.completedAt == walkEnd)
        #expect(workout.finishedAt == walkEnd)
        #expect(workout.durationMinutes == 15)
        #expect(cardio.latest == nil)
    }

    @Test func loggingDoesNothingForAnotherWorkout() throws {
        let other = Workout(planDay: nil, title: "Other", startedAt: .now, source: .app)
        context.insert(other)
        cardio.start(walk, at: .now)
        let running = try #require(cardio.countdown)

        try cardio.log(running, in: other, minutes: 11, at: .now, context: context)

        #expect(!walk.isCompleted)
        #expect(cardio.countdown?.setID == walk.id)
    }

    /// "Finish without the walk" for the ended one, then "Log" for the running one.
    @Test func loggingOneWalkLeavesTheOther() throws {
        let second = try addSecondWalk()
        cardio.start(walk, at: .now - 1000)
        cardio.start(second, at: .now)
        let running = try #require(cardio.countdown)

        try cardio.log(running, in: workout, minutes: 6, at: .now, context: context)

        #expect(second.durationMinutes == 6)
        #expect(second.isCompleted)
        #expect(!walk.isCompleted)
        #expect(askedAbout(by: cardio) == [walk.id])
        #expect(notifications.pendingAt == nil)
    }
}
