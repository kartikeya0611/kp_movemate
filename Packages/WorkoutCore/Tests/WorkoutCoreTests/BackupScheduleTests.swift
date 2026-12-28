import Foundation
import Testing
@testable import WorkoutCore

@MainActor
struct BackupScheduleTests {
    /// Holds the schedule, because `#expect` can't call something that changes a struct.
    @MainActor
    private final class Phone {
        private var schedule = BackupSchedule()

        /// The app was opened, and the look at the folder has ended too.
        func opened(needsBackup: Bool = false, isHeldBack: Bool = false) -> BackupKind? {
            onlyOpened()
            return looked(needsBackup: needsBackup, isHeldBack: isHeldBack)
        }

        func onlyOpened() { schedule.opened() }

        func looked(needsBackup: Bool = false, isHeldBack: Bool = false) -> BackupKind? {
            schedule.lookedAtFolder(needsBackup: needsBackup, isHeldBack: isHeldBack)
        }

        func saved(finishedRose: Bool = false, isHeldBack: Bool = false) -> BackupKind? {
            schedule.saved(finishedRose: finishedRose, isHeldBack: isHeldBack)
        }

        func left(
            hasChanges: Bool = false, isHeldBack: Bool = false, workoutIsEnding: Bool = false
        ) -> (start: BackupKind?, needsBackgroundTime: Bool) {
            schedule.left(hasChanges: hasChanges, isHeldBack: isHeldBack, workoutIsEnding: workoutIsEnding)
        }

        func workoutEndingIsOver() -> Bool { schedule.workoutEndingIsOver() }
        func manual() -> BackupKind? { schedule.manual() }
        func dataWasReplaced() { schedule.dataWasReplaced() }

        func ended(
            succeeded: Bool = true, hasChanges: Bool = false, isHeldBack: Bool = false, mayBackUp: Bool = true
        ) -> (next: BackupKind?, isIdle: Bool) {
            schedule.ended(
                succeeded: succeeded, hasChanges: hasChanges, isHeldBack: isHeldBack, mayBackUp: mayBackUp)
        }
    }

    private let phone = Phone()

    // MARK: After a save

    @Test func finishingAWorkoutBacksUpAtOnce() {
        #expect(phone.saved(finishedRose: true) == .finished)
        let after = phone.ended()
        #expect(after.next == nil)
        #expect(after.isIdle)
    }

    @Test func anyOtherChangeWaitsUntilTheAppIsLeft() {
        #expect(phone.saved() == nil)
        let leaving = phone.left(hasChanges: true)
        #expect(leaving.start == .changes)
        #expect(leaving.needsBackgroundTime)
    }

    @Test func leavingWithoutAChangeDoesNothing() {
        let leaving = phone.left()
        #expect(leaving.start == nil)
        #expect(leaving.needsBackgroundTime == false)
    }

    // MARK: During a workout

    @Test func anUnfinishedWorkoutHoldsEverythingBackUntilItEnds() {
        #expect(phone.saved(isHeldBack: true) == nil)
        // A history file opened during the workout.
        #expect(phone.saved(finishedRose: true, isHeldBack: true) == nil)
        #expect(phone.left(hasChanges: true, isHeldBack: true).start == nil)
        #expect(phone.opened(needsBackup: true, isHeldBack: true) == nil)

        #expect(phone.saved(finishedRose: true) == .finished)
    }

    @Test func importedWorkoutsGoWhenTheWorkoutIsDiscarded() {
        #expect(phone.saved(finishedRose: true, isHeldBack: true) == nil)
        #expect(phone.saved() == .finished)
    }

    @Test func aWorkoutHoldsBackupsBackForUnderTwelveHours() {
        let now = Date(timeIntervalSinceReferenceDate: 820_000_000)
        func isHeldBack(hours: Double) -> Bool {
            BackupSchedule.isHeldBack(unfinishedSince: now.addingTimeInterval(-hours * 3600), now: now)
        }
        #expect(isHeldBack(hours: 0))
        #expect(isHeldBack(hours: 12 - 1.0 / 60))
        #expect(isHeldBack(hours: 12) == false)
        // Started while the phone's clock was wrong. It must not hold them back until that date.
        #expect(isHeldBack(hours: -48) == false)
        #expect(BackupSchedule.isHeldBack(unfinishedSince: nil, now: now) == false)
    }

    // MARK: Leaving while a workout is being ended

    @Test func finishAndLockKeepsTheTimeUntilTheBackupIsWritten() {
        let leaving = phone.left(hasChanges: true, isHeldBack: true, workoutIsEnding: true)
        #expect(leaving.start == nil)
        #expect(leaving.needsBackgroundTime)

        #expect(phone.saved(finishedRose: true) == .finished)
        #expect(phone.workoutEndingIsOver() == false)
        #expect(phone.ended().isIdle)
    }

    @Test func aBackupThatEndsBeforeTheWorkoutDoesKeepsTheTime() {
        #expect(phone.manual() == .manual)
        #expect(phone.left(isHeldBack: true, workoutIsEnding: true).needsBackgroundTime)

        let after = phone.ended(hasChanges: true, isHeldBack: true)
        #expect(after.next == nil)
        #expect(after.isIdle == false)
        #expect(phone.saved(finishedRose: true) == .finished)
    }

    /// Discarding adds no finished workout, but what changed during the workout is owed, and leaving has passed.
    @Test func discardAndLockBacksUpWhatChangedMeanwhile() {
        #expect(phone.left(hasChanges: true, isHeldBack: true, workoutIsEnding: true).needsBackgroundTime)
        #expect(phone.saved() == .changes)
        #expect(phone.workoutEndingIsOver() == false)
        #expect(phone.ended().isIdle)
    }

    @Test func theTimeIsGivenBackWhenTheWorkoutCouldNotBeEnded() {
        _ = phone.left(hasChanges: true, isHeldBack: true, workoutIsEnding: true)
        #expect(phone.workoutEndingIsOver())
        // An ordinary save now.
        #expect(phone.saved() == nil)
    }

    /// A workout open for more than 12 hours holds nothing back, but one backup of the finished one is enough.
    @Test func leavingWaitsForTheWorkoutThatIsBeingEnded() {
        let leaving = phone.left(hasChanges: true, workoutIsEnding: true)
        #expect(leaving.start == nil)
        #expect(leaving.needsBackgroundTime)
    }

    // MARK: One at a time

    @Test func aChangeDuringABackupLeadsToAnotherAfterIt() {
        _ = phone.saved(finishedRose: true)
        #expect(phone.saved() == nil)
        let leaving = phone.left(hasChanges: true)
        #expect(leaving.start == nil)
        #expect(leaving.needsBackgroundTime)

        let first = phone.ended(hasChanges: true)
        #expect(first.next == .changes)
        #expect(first.isIdle == false)
        #expect(phone.ended().isIdle)
    }

    @Test func aWorkoutFinishedDuringABackupGetsItsOwn() {
        #expect(phone.left(hasChanges: true).start == .changes)
        #expect(phone.saved(finishedRose: true) == nil)
        #expect(phone.ended(hasChanges: true).next == .finished)
        #expect(phone.ended().next == nil)
    }

    @Test func aWorkoutStartedDuringABackupHoldsTheNextOneBack() {
        #expect(phone.left(hasChanges: true).start == .changes)
        #expect(phone.ended(hasChanges: true, isHeldBack: true).next == nil)
    }

    @Test func openingDuringABackupStartsNoSecondOne() {
        #expect(phone.left(hasChanges: true).start == .changes)
        #expect(phone.opened(needsBackup: true) == nil)
    }

    // MARK: Back up now

    @Test func manualWorksDuringAWorkoutButNotDuringABackup() {
        #expect(phone.saved(isHeldBack: true) == nil)
        #expect(phone.manual() == .manual)
        #expect(phone.manual() == nil)
    }

    /// Choosing another folder cuts the one under way short, so that one fails.
    @Test(arguments: [true, false])
    func oneAskedForDuringABackupComesOnceAfterIt(firstSucceeds: Bool) {
        #expect(phone.saved(finishedRose: true) == .finished)
        #expect(phone.manual() == nil)

        let after = phone.ended(succeeded: firstSucceeds, hasChanges: true, isHeldBack: true)
        #expect(after.next == .manual)
        #expect(after.isIdle == false)
        #expect(phone.ended().next == nil)
    }

    // MARK: Opening and failing

    @Test func openingBacksUpOnlyWhatIsOwed() {
        #expect(phone.opened() == nil)
        #expect(phone.opened(needsBackup: true) == .changes)
    }

    @Test func aFailureIsTriedAgainAtTheNextOpeningOnly() {
        #expect(phone.opened(needsBackup: true) == .changes)
        let after = phone.ended(succeeded: false, hasChanges: true)
        #expect(after.next == nil)
        #expect(after.isIdle)
        #expect(phone.saved() == nil)
        #expect(phone.left(hasChanges: true).start == nil)

        #expect(phone.opened(needsBackup: true) == .changes)
    }

    /// The opening itself starts nothing during a workout, but leaving after it does.
    @Test func openingDuringAWorkoutEndsTheWaitAfterAFailure() {
        #expect(phone.opened(needsBackup: true) == .changes)
        _ = phone.ended(succeeded: false, hasChanges: true)
        #expect(phone.opened(needsBackup: true, isHeldBack: true) == nil)
        #expect(phone.left(hasChanges: true).start == .changes)
    }

    @Test func aFailedBackupOfAWorkoutIsStillOneOfAWorkout() {
        #expect(phone.saved(finishedRose: true) == .finished)
        #expect(phone.ended(succeeded: false, hasChanges: true).next == nil)
        // Not again by an ordinary save.
        #expect(phone.saved() == nil)
        #expect(phone.opened(needsBackup: true) == .finished)
    }

    /// It has something new to save, so it isn't the same try again.
    @Test func aNewWorkoutIsBackedUpAlsoAfterAFailure() {
        #expect(phone.opened(needsBackup: true) == .changes)
        _ = phone.ended(succeeded: false, hasChanges: true)
        #expect(phone.saved(finishedRose: true) == .finished)
    }

    @Test func aManualBackupThatWorksEndsTheWaitAfterAFailure() {
        #expect(phone.opened(needsBackup: true) == .changes)
        _ = phone.ended(succeeded: false, hasChanges: true)
        #expect(phone.manual() == .manual)
        _ = phone.ended()
        #expect(phone.left(hasChanges: true).start == .changes)
    }

    /// The look can take 10 seconds, and the app is often left before that.
    @Test func leavingBeforeTheLookHasEndedTriesAgainAfterAFailure() {
        #expect(phone.opened(needsBackup: true) == .changes)
        _ = phone.ended(succeeded: false, hasChanges: true)
        phone.onlyOpened()
        #expect(phone.left(hasChanges: true).start == .changes)
    }

    @Test func theLookDoesNotRepeatABackupThatFailedSinceTheOpening() {
        phone.onlyOpened()
        #expect(phone.saved(finishedRose: true) == .finished)
        _ = phone.ended(succeeded: false, hasChanges: true)
        #expect(phone.looked(needsBackup: true) == nil)
        #expect(phone.opened(needsBackup: true) == .finished)
    }

    /// Such as one that went on in the background. It isn't the try that comes with opening the app.
    @Test func aBackupFromBeforeTheOpeningThatFailsIsTriedAgain() {
        #expect(phone.saved(finishedRose: true) == .finished)
        phone.onlyOpened()
        #expect(phone.ended(succeeded: false, hasChanges: true).next == nil)
        #expect(phone.looked(needsBackup: true) == .finished)
        // This one was the try.
        _ = phone.ended(succeeded: false, hasChanges: true)
        #expect(phone.looked(needsBackup: true) == nil)
        #expect(phone.left(hasChanges: true).start == nil)
    }

    // MARK: Restoring

    @Test func aBackupCutShortByARestoreIsNoFailure() {
        #expect(phone.saved(finishedRose: true) == .finished)
        phone.dataWasReplaced()

        let after = phone.ended(succeeded: false)
        #expect(after.next == nil)
        #expect(after.isIdle)
        // Only a change, not the workout that is gone.
        #expect(phone.left(hasChanges: true).start == .changes)
    }

    @Test func aRestoreEndsTheWaitAfterAnEarlierFailure() {
        #expect(phone.saved(finishedRose: true) == .finished)
        _ = phone.ended(succeeded: false, hasChanges: true)
        phone.dataWasReplaced()
        #expect(phone.left(hasChanges: true).start == .changes)
    }

    /// The run the restore cut short is still ending. Leaving can't start anything then.
    @Test func aChangeAfterARestoreFollowsTheBackupItCutShort() {
        #expect(phone.manual() == .manual)
        phone.dataWasReplaced()
        #expect(phone.left(hasChanges: true).start == nil)
        #expect(phone.ended(succeeded: false, hasChanges: true).next == .changes)
        // An ordinary one again, so its failure counts.
        _ = phone.ended(succeeded: false, hasChanges: true)
        #expect(phone.left(hasChanges: true).start == nil)
    }

    @Test func oneAskedForBeforeARestoreIsDropped() {
        #expect(phone.saved(finishedRose: true) == .finished)
        #expect(phone.manual() == nil)
        phone.dataWasReplaced()
        #expect(phone.ended(succeeded: false).next == nil)
    }

    /// The screens for restoring are open, but nothing was restored yet.
    @Test func nothingStartsWhileBackupsMayNot() {
        #expect(phone.saved(finishedRose: true) == .finished)
        #expect(phone.manual() == nil)
        let after = phone.ended(hasChanges: true, mayBackUp: false)
        #expect(after.next == nil)
        #expect(after.isIdle)
    }

    /// The last screen of a restore can ask for a backup folder, and is still open then.
    @Test func oneAskedForAfterARestoreIsMade() {
        #expect(phone.saved(finishedRose: true) == .finished)
        phone.dataWasReplaced()
        #expect(phone.manual() == nil)
        #expect(phone.ended(succeeded: false, mayBackUp: false).next == .manual)
        #expect(phone.manual() == nil)
        #expect(phone.ended(mayBackUp: false).next == .manual)
        #expect(phone.ended(hasChanges: true, mayBackUp: false).next == nil)
    }

    @Test func aRestoreLongAgoDoesNotLetOneStartWhileBackupsMayNot() {
        phone.dataWasReplaced()
        #expect(phone.left(hasChanges: true).start == .changes)
        #expect(phone.manual() == nil)
        #expect(phone.ended(mayBackUp: false).next == nil)
    }
}
