import Foundation

/// Decides when a backup is made. Like `MuseSchedule` it has no timers and does nothing itself: the app tells it
/// what happened, starts the backup it answers with, and calls `ended` after each one.
///
/// Whether there is something to back up is stored in `BackupMemory`, so forgetting all of this when the app is
/// closed loses no change.
public struct BackupSchedule: Sendable {
    /// How long an unfinished workout holds backups back. A forgotten one mustn't stop them for good.
    private static let longestWorkout: TimeInterval = 12 * 3600

    private var isRunning = false
    /// Whether a workout was finished that no backup was started for yet, or only one that failed.
    private var finishedIsOwed = false
    /// Whether the backup under way is one of a finished workout.
    private var runCoversFinished = false
    /// Whether the user asked for one while another was under way.
    private var manualIsOwed = false
    /// Whether one failed since the app was opened. Trying again at once would mostly fail the same way.
    private var hasFailed = false
    /// Whether the app was left while a workout was being ended, and the save that does it hasn't come yet.
    private var workoutIsEnding = false

    public init() {}

    private mutating func start(_ kind: BackupKind) -> BackupKind {
        isRunning = true
        runCoversFinished = finishedIsOwed
        finishedIsOwed = false
        return kind
    }

    /// The kind of an automatic backup.
    private mutating func startOwed() -> BackupKind {
        start(finishedIsOwed ? .finished : .changes)
    }

    // MARK: What happens in the app

    /// The app was opened. `needsBackup`: something isn't backed up, there is a problem, or no backup yet.
    /// This also gives one more try after a failure.
    public mutating func opened(needsBackup: Bool, isHeldBack: Bool) -> BackupKind? {
        hasFailed = false
        workoutIsEnding = false
        guard needsBackup, !isHeldBack, !isRunning else { return nil }
        return startOwed()
    }

    /// Something was saved. A finished workout is backed up at once, and anything else when the app is left.
    /// `finishedRose`: there are more finished workouts than before.
    public mutating func saved(finishedRose: Bool, isHeldBack: Bool) -> BackupKind? {
        if finishedRose { finishedIsOwed = true }
        guard !isHeldBack else { return nil }
        // The app has been left already, so nothing else would start the backup of what changed meanwhile.
        let endedAfterLeaving = workoutIsEnding
        workoutIsEnding = false
        guard !isRunning, finishedRose || !hasFailed, finishedIsOwed || endedAfterLeaving else { return nil }
        return startOwed()
    }

    /// The app was left. `workoutIsEnding`: the user chose Finish or Discard, and it is carried out in a moment;
    /// its save then starts the backup. When `needsBackgroundTime`, ask iOS for extra time first and keep it
    /// until `ended` or `workoutEndingIsOver` says that it can be given back.
    public mutating func left(
        hasChanges: Bool, isHeldBack: Bool, workoutIsEnding: Bool
    ) -> (start: BackupKind?, needsBackgroundTime: Bool) {
        self.workoutIsEnding = workoutIsEnding
        let starts = hasChanges && !isHeldBack && !workoutIsEnding && !isRunning && !hasFailed
        let kind = starts ? startOwed() : nil
        return (kind, isRunning || workoutIsEnding)
    }

    /// The app has tried to end the workout, or there is no more time to wait for it. Returns whether no backup
    /// is running, so that the extra time can be given back.
    public mutating func workoutEndingIsOver() -> Bool {
        workoutIsEnding = false
        return !isRunning
    }

    /// The user tapped "Back up now" or chose a folder. Nil while a backup is running; theirs then comes after it,
    /// however that one ends: choosing a folder cuts it short.
    public mutating func manual() -> BackupKind? {
        guard isRunning else { return start(.manual) }
        manualIsOwed = true
        return nil
    }

    /// The backup under way has ended. A change during it leads to another, and so does the user's wish. When `isIdle`, the extra time can be
    /// given back.
    public mutating func ended(
        succeeded: Bool, hasChanges: Bool, isHeldBack: Bool
    ) -> (next: BackupKind?, isIdle: Bool) {
        isRunning = false
        hasFailed = !succeeded
        if !succeeded, runCoversFinished { finishedIsOwed = true }
        let next: BackupKind?
        if manualIsOwed {
            manualIsOwed = false
            next = start(.manual)
        } else {
            next = succeeded && hasChanges && !isHeldBack ? startOwed() : nil
        }
        return (next, next == nil && !workoutIsEnding)
    }

    // MARK: Unfinished workouts

    /// Whether an unfinished workout, started at `unfinishedSince`, holds automatic backups back: for less than
    /// 12 hours. A start in the future, from when the phone's clock was wrong, doesn't hold them back until then.
    public static func isHeldBack(unfinishedSince: Date?, now: Date) -> Bool {
        guard let unfinishedSince else { return false }
        return abs(now.timeIntervalSince(unfinishedSince)) < longestWorkout
    }
}
