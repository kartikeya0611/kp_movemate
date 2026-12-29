import Foundation
import Testing
@testable import WorkoutCore

@MainActor
struct RestControllerTests {
    private let defaults = InMemoryDefaults()
    private let notifications = FakeNotifications()
    private let rest: RestController

    init() {
        rest = RestController(defaults: defaults, notifications: notifications)
    }

    /// A 90 s rest that began `age` seconds ago.
    private func timer(owner: RestOwner, age: TimeInterval = 10) -> RestTimer {
        RestTimer(
            setID: UUID(), startedAt: .now.addingTimeInterval(-age), seconds: 90, nextLabel: "Set 2 · A", owner: owner
        )
    }

    /// Whether the notification is due at the end of the current rest, give or take the time the test takes.
    private func isScheduledAtTheEnd() throws -> Bool {
        let end = try #require(rest.timer).endsAt
        guard let pendingAt = notifications.pendingAt else { return false }
        return abs(pendingAt.timeIntervalSince(end)) < 1
    }

    // MARK: - Who announces the rest

    @Test func phoneRestSchedules() throws {
        let setID = UUID()
        rest.start(seconds: 90, setID: setID, label: "Set 2 · A")

        #expect(rest.timer?.setID == setID)
        #expect(rest.timer?.owner == .phone)
        #expect(try isScheduledAtTheEnd())
        #expect(notifications.title == "Rest over")
        #expect(notifications.body == "next: Set 2 · A")
    }

    @Test func asksForPermissionOnlyOnce() {
        rest.start(seconds: 90, setID: UUID(), label: "")
        rest.start(seconds: 90, setID: UUID(), label: "")
        #expect(notifications.permissionCount == 1)
    }

    @Test(arguments: [true, false])
    func watchRestSchedulesNothing(isWatchReachable: Bool) {
        rest.isWatchReachable = { isWatchReachable }
        rest.replace(with: timer(owner: .watch))
        #expect(rest.timer != nil)
        #expect(notifications.scheduleCount == 0)
        #expect(notifications.permissionCount == 0)
    }

    @Test func watchRestReplacingAPhoneRestCancelsItsAlert() {
        rest.start(seconds: 90, setID: UUID(), label: "")
        rest.replace(with: timer(owner: .watch))
        #expect(notifications.pendingAt == nil)
        #expect(notifications.cancelCount == 1)
    }

    @Test func alertAlreadyDueIsLeftAlone() {
        rest.replace(with: timer(owner: .phone, age: 91))
        rest.replace(with: timer(owner: .watch))
        rest.replace(with: timer(owner: .phone, age: 91))
        rest.clearEnded()
        #expect(rest.timer == nil)
        // One cancel: the running Watch rest being replaced. Neither finished rest causes one.
        #expect(notifications.cancelCount == 1)
    }

    @Test func skipCancelsTheAlert() {
        rest.start(seconds: 90, setID: UUID(), label: "")
        rest.skip()
        #expect(rest.timer == nil)
        #expect(notifications.pendingAt == nil)
    }

    // MARK: - Changing the time

    @Test(arguments: [15, -15])
    func changingAPhoneRestReschedules(seconds: Int) throws {
        let original = timer(owner: .phone)
        rest.replace(with: original)
        rest.adjust(by: seconds)
        #expect(rest.timer?.endsAt == original.endsAt.addingTimeInterval(TimeInterval(seconds)))
        #expect(try isScheduledAtTheEnd())
        #expect(notifications.scheduleCount == 2)
    }

    @Test func changeTheWatchCantBeToldSchedulesUntilItIsReachable() throws {
        rest.replace(with: timer(owner: .watch))
        rest.isWatchReachable = { false }
        rest.adjust(by: 15)
        #expect(try isScheduledAtTheEnd())

        rest.isWatchReachable = { true }
        rest.watchBecameReachable()
        #expect(notifications.pendingAt == nil)

        // The mark is gone: with a new change that does get through, the phone stays silent.
        rest.adjust(by: 15)
        #expect(notifications.pendingAt == nil)
    }

    /// The Watch still looks reachable, but the message with the new time failed.
    @Test func changeThatFailedToSendSchedulesUntilItIsReachable() throws {
        rest.replace(with: timer(owner: .watch))
        rest.adjust(by: 15)
        #expect(notifications.pendingAt == nil)

        rest.watchMissed(try #require(rest.timer))
        #expect(try isScheduledAtTheEnd())

        rest.watchBecameReachable()
        #expect(notifications.pendingAt == nil)

        // Sent again on reconnecting, and that failed as well.
        rest.watchMissed(try #require(rest.timer))
        #expect(try isScheduledAtTheEnd())
    }

    @Test func failedSendWithoutATimeChangeHereSchedulesNothing() throws {
        // The Watch made this rest, so it knows the end already.
        rest.replace(with: timer(owner: .watch))
        rest.watchMissed(try #require(rest.timer))
        #expect(notifications.scheduleCount == 0)

        // A failure about an earlier rest says nothing about this one.
        rest.adjust(by: 15)
        let changed = try #require(rest.timer)
        rest.replace(with: timer(owner: .watch))
        rest.watchMissed(changed)
        rest.watchMissed(try #require(rest.timer))
        #expect(notifications.scheduleCount == 0)
    }

    // MARK: - A card taking over the alert

    @Test func theCardTakingOverCancelsTheNotification() throws {
        rest.start(seconds: 90, setID: UUID(), label: "Set 2 · A")
        #expect(rest.phoneAnnouncesAt == rest.timer?.endsAt)
        #expect(rest.alertTitle == "Rest over")
        #expect(rest.alertBody == "next: Set 2 · A")

        rest.cardTookOver()
        rest.cardTookOver()
        #expect(notifications.pendingAt == nil)
        #expect(notifications.cancelCount == 1)

        rest.cardGaveBack()
        rest.cardGaveBack()
        #expect(try isScheduledAtTheEnd())
        #expect(notifications.scheduleCount == 2)
    }

    @Test func givingBackWhatWasNeverTakenSchedulesNothingMore() {
        rest.start(seconds: 90, setID: UUID(), label: "")
        rest.cardGaveBack()
        #expect(notifications.scheduleCount == 1)
    }

    @Test func givingBackAfterSkipSchedulesNothing() {
        rest.start(seconds: 90, setID: UUID(), label: "")
        rest.cardTookOver()
        rest.skip()
        rest.cardGaveBack()
        #expect(rest.phoneAnnouncesAt == nil)
        #expect(notifications.pendingAt == nil)
        #expect(notifications.scheduleCount == 1)
    }

    /// A rest that has run out has a notification that is due now, or none.
    @Test func aRestThatRanOutIsNeitherCancelledNorScheduled() {
        rest.replace(with: timer(owner: .phone, age: 91))
        #expect(rest.phoneAnnouncesAt == nil)
        rest.cardTookOver()
        rest.cardGaveBack()
        #expect(notifications.cancelCount == 0)
        #expect(notifications.scheduleCount == 0)
    }

    @Test func theWatchAnnouncesItsOwnRest() {
        rest.replace(with: timer(owner: .watch))
        #expect(rest.phoneAnnouncesAt == nil)
        rest.cardTookOver()
        rest.cardGaveBack()
        #expect(notifications.scheduleCount == 0)
    }

    @Test func changingTheTimeGivesTheAlertBackToTheNotification() throws {
        rest.start(seconds: 90, setID: UUID(), label: "")
        rest.cardTookOver()
        rest.adjust(by: 15)
        #expect(try isScheduledAtTheEnd())

        // So the card can take it over once more.
        rest.cardTookOver()
        #expect(notifications.pendingAt == nil)
    }

    /// The phone stands in for a Watch that missed a time change, and the card can do that instead.
    @Test func theWatchComingAndGoingKeepsTrackOfTheAlert() throws {
        rest.replace(with: timer(owner: .watch))
        rest.adjust(by: 15)
        rest.watchMissed(try #require(rest.timer))
        #expect(rest.phoneAnnouncesAt == rest.timer?.endsAt)
        rest.cardTookOver()
        #expect(notifications.pendingAt == nil)

        rest.watchBecameReachable()
        #expect(rest.phoneAnnouncesAt == nil)
        rest.watchMissed(try #require(rest.timer))
        #expect(try isScheduledAtTheEnd())
        rest.cardTookOver()
        #expect(notifications.pendingAt == nil)
    }

    /// The app may have been killed between saving the rest and scheduling its alert.
    @Test func afterRestoreTheFirstGiveBackSchedules() {
        rest.start(seconds: 90, setID: UUID(), label: "")
        let relaunched = RestController(defaults: defaults, notifications: notifications)
        relaunched.restore()
        relaunched.cardGaveBack()
        relaunched.cardGaveBack()
        #expect(notifications.scheduleCount == 2)
    }

    @Test func afterRestoreTheFirstTakeOverCancels() {
        rest.start(seconds: 90, setID: UUID(), label: "")
        let relaunched = RestController(defaults: defaults, notifications: notifications)
        relaunched.restore()
        relaunched.cardTookOver()
        #expect(notifications.pendingAt == nil)
    }

    // MARK: - The last rest

    @Test func aRestThatRanOutStaysTheLatest() {
        let ended = timer(owner: .phone, age: 91)
        rest.replace(with: ended)
        #expect(rest.latest == ended)
        rest.clearEnded()
        #expect(rest.timer == nil)
        #expect(rest.latest == ended)

        let relaunched = RestController(defaults: defaults, notifications: notifications)
        relaunched.restore()
        #expect(relaunched.timer == nil)
        #expect(relaunched.latest == ended)
    }

    @Test func aRestThatRanOutWhileClosedIsTheLatest() {
        let ended = timer(owner: .phone, age: 91)
        rest.replace(with: ended)
        for _ in 1...2 {
            let relaunched = RestController(defaults: defaults, notifications: notifications)
            relaunched.restore()
            #expect(relaunched.latest == ended)
        }
    }

    enum Forgetting: CaseIterable { case start, replace, replaceWithNothing, skip }

    @Test(arguments: Forgetting.allCases)
    func theLastRestIsForgotten(by change: Forgetting) {
        rest.replace(with: timer(owner: .phone, age: 91))
        rest.clearEnded()
        switch change {
        case .start: rest.start(seconds: 90, setID: UUID(), label: "")
        case .replace: rest.replace(with: timer(owner: .watch))
        case .replaceWithNothing: rest.replace(with: nil)
        case .skip: rest.skip()
        }
        #expect(rest.latest == rest.timer)
        #expect(defaults.data(forKey: "endedRest") == nil)
    }

    // MARK: - Keeping the rest

    @Test func restoreKeepsARunningRest() {
        let running = timer(owner: .watch)
        rest.replace(with: running)
        let relaunched = RestController(defaults: defaults, notifications: notifications)
        relaunched.restore()
        #expect(relaunched.timer == running)
        #expect(notifications.cancelCount == 0)
    }

    @Test func restoreDropsAnEndedRest() {
        rest.replace(with: timer(owner: .phone, age: 91))
        #expect(defaults.data(forKey: "restTimer") != nil)
        let relaunched = RestController(defaults: defaults, notifications: notifications)
        relaunched.restore()
        #expect(relaunched.timer == nil)
        #expect(defaults.data(forKey: "restTimer") == nil)
    }

    @Test func replaceKeepsTheTimerExactly() {
        let changedAt = Date.now.addingTimeInterval(-3)
        let original = timer(owner: .watch, age: 20)
        let given = original.ending(at: original.endsAt.addingTimeInterval(30), changedAt: changedAt)
        rest.replace(with: given)
        #expect(rest.timer == given)
        #expect(rest.timer?.owner == .watch)
        #expect(rest.timer?.startedAt == original.startedAt)
        #expect(rest.timer?.changedAt == changedAt)
    }

    // MARK: - Telling others

    @Test func everyListenerHearsAChange() {
        var heard: [String] = []
        rest.addChangeListener { heard.append("first") }
        rest.addChangeListener { heard.append("second") }

        /// Whether each listener ran once, in order, since the last check.
        func eachHeardOne() -> Bool {
            defer { heard = [] }
            return heard == ["first", "second"]
        }

        rest.start(seconds: 90, setID: UUID(), label: "")
        #expect(eachHeardOne())
        rest.adjust(by: 15)
        #expect(eachHeardOne())
        rest.skip()
        #expect(eachHeardOne())
        rest.replace(with: timer(owner: .phone, age: 91))
        #expect(eachHeardOne())
        rest.clearEnded()
        #expect(eachHeardOne())
        // Nothing left to clear.
        rest.clearEnded()
        #expect(heard.isEmpty)
    }

    // MARK: - Skip on the Lock Screen card

    @Test func skipFromCardCancelsARunningRest() {
        rest.start(seconds: 90, setID: UUID(), label: "")
        rest.skipFromCard()
        #expect(rest.timer == nil)
        #expect(notifications.pendingAt == nil)
        #expect(notifications.cancelCount == 1)
    }

    @Test func skipFromCardKeepsADueNotification() {
        rest.replace(with: timer(owner: .phone, age: 91))
        let cancelCount = notifications.cancelCount
        rest.skipFromCard()
        #expect(rest.timer == nil)
        #expect(notifications.cancelCount == cancelCount)
    }

    @Test func skipFromCardWithNoRestDoesNothing() {
        var changeCount = 0
        rest.addChangeListener { changeCount += 1 }
        rest.skipFromCard()
        #expect(changeCount == 0)
        #expect(notifications.cancelCount == 0)
    }
}
