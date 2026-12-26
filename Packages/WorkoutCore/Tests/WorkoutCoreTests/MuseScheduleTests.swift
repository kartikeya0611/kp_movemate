import Foundation
import Testing
@testable import WorkoutCore

@MainActor
struct MuseScheduleTests {
    /// Holds the schedule, because `#expect` can't call something that changes a struct.
    @MainActor
    private final class Phone {
        private var schedule = MuseSchedule()

        var mayApply: Bool { schedule.mayApply }

        func becameActive() { schedule.becameActive() }
        func switchedOff() { schedule.switchedOff() }
        func workoutEndingIsOver() -> Bool { schedule.workoutEndingIsOver() }
        func syncStarted() { schedule.syncStarted() }
        func syncEnded() -> Bool { schedule.syncEnded() }
        func retries(shouldRetry: Bool) -> Bool { schedule.retries(shouldRetry: shouldRetry) }

        func saved(
            isOn: Bool = true, sendsChanges: Bool = true, workoutIsUnfinished: Bool = false
        ) -> MuseSchedule.AfterSave {
            schedule.saved(isOn: isOn, sendsChanges: sendsChanges, workoutIsUnfinished: workoutIsUnfinished)
        }

        func delayEnded(sendsChanges: Bool = true, workoutIsUnfinished: Bool = false) -> Bool {
            schedule.delayEnded(sendsChanges: sendsChanges, workoutIsUnfinished: workoutIsUnfinished)
        }

        func left(
            sendsChanges: Bool = true, workoutIsUnfinished: Bool = false, workoutIsEnding: Bool = false
        ) -> MuseSchedule.Leaving {
            schedule.left(
                sendsChanges: sendsChanges, workoutIsUnfinished: workoutIsUnfinished, workoutIsEnding: workoutIsEnding)
        }

        func applied(failed: Bool, hasNewResults: Bool) -> Bool {
            schedule.applied(failed: failed, hasNewResults: hasNewResults)
        }
    }

    private let phone = Phone()

    /// Opened, with nothing going on.
    init() {
        phone.becameActive()
    }

    // MARK: After a save

    @Test func aSavedChangeIsSentWhenTheDelayEnds() {
        #expect(phone.saved() == .startDelay)
        #expect(phone.delayEnded())
        // It isn't waiting any more.
        #expect(!phone.delayEnded())
    }

    @Test func whileOffASaveStartsNoDelay() {
        #expect(phone.saved(isOn: false) == .nothing)
        #expect(!phone.delayEnded())
    }

    @Test func whileTheAppIsLeftASaveStartsNoDelay() {
        _ = phone.left()
        #expect(phone.saved() == .nothing)
    }

    @Test func aRefusedKeyOrAnUnfinishedWorkoutHoldsAChangeBack() {
        _ = phone.saved()
        #expect(!phone.delayEnded(sendsChanges: false))
        _ = phone.saved()
        #expect(!phone.delayEnded(workoutIsUnfinished: true))
        // The save that ends the workout.
        #expect(phone.saved() == .startDelay)
        #expect(phone.delayEnded())
    }

    // MARK: Leaving

    @Test func leavingSendsAWaitingChangeAtOnce() {
        _ = phone.saved()
        let leaving = phone.left()
        #expect(leaving == .init(startsSync: true, needsBackgroundTime: true))
        #expect(!phone.delayEnded())
    }

    @Test func leavingWithNothingWaitingDoesNothing() {
        let nothing = MuseSchedule.Leaving(startsSync: false, needsBackgroundTime: false)
        #expect(phone.left() == nothing)

        // Neither does a change that was sent already.
        phone.becameActive()
        _ = phone.saved()
        _ = phone.delayEnded()
        phone.syncStarted()
        _ = phone.syncEnded()
        #expect(phone.left() == nothing)
    }

    /// `sendsChanges` is false while off and when the key is refused.
    @Test(arguments: [(false, false), (true, true), (false, true)])
    func leavingFollowsTheSameRulesAsTheDelay(sendsChanges: Bool, workoutIsUnfinished: Bool) {
        _ = phone.saved()
        let leaving = phone.left(sendsChanges: sendsChanges, workoutIsUnfinished: workoutIsUnfinished)
        #expect(leaving == .init(startsSync: false, needsBackgroundTime: false))
    }

    @Test func leavingWhileOffSendsNothing() {
        _ = phone.saved()
        phone.switchedOff()
        #expect(phone.left()
            == .init(startsSync: false, needsBackgroundTime: false))
    }

    @Test func leavingDuringASyncNeedsTimeForIt() {
        phone.syncStarted()
        #expect(phone.left()
            == .init(startsSync: false, needsBackgroundTime: true))
    }

    @Test func aChangeWaitingDuringASyncGetsOneOfItsOwn() {
        phone.syncStarted()
        _ = phone.saved()
        #expect(phone.left()
            == .init(startsSync: true, needsBackgroundTime: true))
        phone.syncStarted()
        // The time is given back only when both are done.
        #expect(!phone.syncEnded())
        #expect(phone.syncEnded())
    }

    @Test func comingBackWithinTheDelaySendsTheChangeOnce() {
        _ = phone.saved()
        #expect(phone.left().startsSync)
        phone.becameActive()
        #expect(!phone.delayEnded())
        #expect(!phone.left().startsSync)
        // A change made after coming back isn't lost.
        phone.becameActive()
        #expect(phone.saved() == .startDelay)
        #expect(phone.delayEnded())
    }

    /// Finish, then lock the phone at once: the workout screen is still sliding away, and the save that ends the
    /// workout only comes after that.
    @Test func aWorkoutEndedWhileLeavingIsSentAtOnce() {
        #expect(phone.left(workoutIsUnfinished: true, workoutIsEnding: true)
            == .init(startsSync: false, needsBackgroundTime: true))
        #expect(phone.saved(workoutIsUnfinished: true) == .nothing)
        #expect(phone.saved() == .syncNow)
        // Only that one: later saves, such as from the Watch, wait for the next opening.
        #expect(phone.saved() == .nothing)
    }

    @Test func aWorkoutEndedWhileLeavingIsHeldBackLikeAnyChange() {
        #expect(phone.left(sendsChanges: false, workoutIsUnfinished: true, workoutIsEnding: true)
            == .init(startsSync: false, needsBackgroundTime: false))
        #expect(phone.saved(sendsChanges: false) == .nothing)

        phone.becameActive()
        _ = phone.left(workoutIsUnfinished: true, workoutIsEnding: true)
        phone.switchedOff()
        #expect(phone.saved() == .nothing)
    }

    /// Finishing it failed, or iOS ran out of patience: a later save is not the one that was waited for.
    @Test func aWorkoutThatWasNotEndedIsNoLongerWaitedFor() {
        _ = phone.left(workoutIsUnfinished: true, workoutIsEnding: true)
        // No sync is running, so the extra time can be given back.
        #expect(phone.workoutEndingIsOver())
        #expect(phone.saved() == .nothing)
    }

    @Test func aWorkoutThatWasEndedKeepsTheTimeForItsSync() {
        _ = phone.left(workoutIsUnfinished: true, workoutIsEnding: true)
        #expect(phone.saved() == .syncNow)
        phone.syncStarted()
        #expect(!phone.workoutEndingIsOver())
        #expect(phone.syncEnded())
    }

    @Test func aWorkoutEndedAfterComingBackHasItsDelay() {
        _ = phone.left(workoutIsUnfinished: true, workoutIsEnding: true)
        phone.becameActive()
        #expect(phone.saved() == .startDelay)
        #expect(phone.delayEnded())
    }

    @Test func aPlanThatArrivesAfterLeavingWaitsForTheNextOpening() {
        #expect(phone.mayApply)
        _ = phone.left()
        #expect(!phone.mayApply)
        phone.becameActive()
        #expect(phone.mayApply)
    }

    // MARK: Trying again

    @Test func aFailedSyncIsRetriedOnlyWhileTheAppIsOpen() {
        #expect(phone.retries(shouldRetry: true))
        #expect(!phone.retries(shouldRetry: false))
        _ = phone.left()
        #expect(!phone.retries(shouldRetry: true))
    }

    // MARK: Plans

    @Test func appliedPlansAreReported() {
        #expect(phone.applied(failed: false, hasNewResults: true))
        #expect(phone.mayApply)
    }

    /// A plan that can't be saved: each sync ends by trying to apply what is waiting.
    @Test func aFailingPlanIsTriedOncePerOpening() {
        var tries = 0
        var syncs = 0
        for opening in 1...3 {
            phone.becameActive()
            var syncIsDue = true
            for _ in 1...5 where syncIsDue {
                phone.syncStarted()
                syncs += 1
                _ = phone.syncEnded()
                syncIsDue = false
                if phone.mayApply {
                    tries += 1
                    syncIsDue = phone.applied(failed: true, hasNewResults: false)
                }
            }
            #expect(tries == opening)
            #expect(syncs == opening)
            // Neither does a later sync, such as one that brings a new plan.
            phone.syncStarted()
            _ = phone.syncEnded()
            #expect(!phone.mayApply)
        }
    }

    @Test func whatWorkedBeforeAFailureIsStillReported() {
        #expect(phone.applied(failed: true, hasNewResults: true))
        #expect(!phone.mayApply)
    }

    @Test func applyingWorksAgainAfterTheNextOpening() {
        _ = phone.applied(failed: true, hasNewResults: false)
        _ = phone.left()
        #expect(!phone.mayApply)
        phone.becameActive()
        #expect(phone.mayApply)
        #expect(phone.applied(failed: false, hasNewResults: true))
        #expect(phone.mayApply)
    }
}
