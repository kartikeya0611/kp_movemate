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
        #expect(cardio.unlogged(in: workout) == nil)

        cardio.start(walk, at: start)
        #expect(cardio.unlogged(in: workout)?.setID == walk.id)
        #expect(cardio.unlogged(in: other) == nil)
        cardio.clearEnded(at: start + 900)
        #expect(cardio.unlogged(in: workout)?.setID == walk.id)

        try WorkoutSession.tick(walk, at: .now, in: context)
        #expect(cardio.unlogged(in: workout) == nil)
    }

    @Test func unloggedIsNilAfterStop() {
        cardio.start(walk, at: .now)
        cardio.stop()
        #expect(cardio.unlogged(in: workout) == nil)
    }

    @Test func tickCardioLogsTheMinutesAndStartsNothing() throws {
        let date = Date.now
        try WorkoutSession.tickCardio(walk, minutes: 11, at: date, in: context)

        #expect(walk.durationMinutes == 11)
        #expect(walk.completedAt == date)
        #expect(rest.timer == nil)
        #expect(cardio.countdown == nil)
    }
}
