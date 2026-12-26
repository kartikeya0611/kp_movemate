import Foundation

/// Decides when to sync with the inbox and when plans may be applied. It has no timers and does nothing itself:
/// the app tells it what happened and follows its answers.
public struct MuseSchedule: Sendable {
    public enum AfterSave: Sendable {
        /// Start the delay, again if one is running.
        case startDelay
        case syncNow
        case nothing
    }

    /// What to do when the app is left.
    public struct Leaving: Equatable, Sendable {
        /// Send the change that was still waiting now, instead of when its delay ends.
        public let startsSync: Bool
        /// A sync is running or about to start, so ask iOS for extra time first. It ends with the last sync.
        public let needsBackgroundTime: Bool
    }

    /// Whether the app is open and in use.
    public private(set) var isActive = false
    /// Whether a saved change is waiting for its delay to end.
    private var changeIsWaiting = false
    /// Whether the app was left while a workout was being ended, and the save that does it hasn't come yet.
    private var workoutIsEnding = false
    private var syncsUnderWay = 0
    /// Whether applying failed since the app was opened. Trying again at once would fail the same way.
    /// Newer plans wait too: applied first, they would later be overwritten by the older ones.
    private var applyingFailed = false

    public init() {}

    // MARK: Changes

    /// Something was saved. While the app is left nothing is sent, as opening it syncs anyway, except the
    /// workout that was being ended when it was left.
    public mutating func saved(isOn: Bool, sendsChanges: Bool, workoutIsUnfinished: Bool) -> AfterSave {
        guard isOn else { return .nothing }
        if isActive {
            changeIsWaiting = true
            return .startDelay
        }
        guard workoutIsEnding, !workoutIsUnfinished else { return .nothing }
        workoutIsEnding = false
        return sendsChanges ? .syncNow : .nothing
    }

    /// Returns whether to sync now. During a workout ticking a set would start one each time;
    /// the save that ends the workout starts a new delay.
    public mutating func delayEnded(sendsChanges: Bool, workoutIsUnfinished: Bool) -> Bool {
        defer { changeIsWaiting = false }
        return changeIsWaiting && sendsChanges && !workoutIsUnfinished
    }

    public mutating func switchedOff() {
        changeIsWaiting = false
        workoutIsEnding = false
    }

    // MARK: Opening and leaving the app

    /// Always sync after this: a plan may be waiting. That also sends a change that was still waiting.
    public mutating func becameActive() {
        isActive = true
        changeIsWaiting = false
        workoutIsEnding = false
        applyingFailed = false
    }

    /// `workoutIsEnding`: the user chose Finish or Discard, and it is carried out in a moment.
    public mutating func left(sendsChanges: Bool, workoutIsUnfinished: Bool, workoutIsEnding: Bool) -> Leaving {
        let startsSync = delayEnded(sendsChanges: sendsChanges, workoutIsUnfinished: workoutIsUnfinished)
        isActive = false
        self.workoutIsEnding = workoutIsEnding && sendsChanges
        return Leaving(
            startsSync: startsSync, needsBackgroundTime: startsSync || self.workoutIsEnding || syncsUnderWay > 0)
    }

    /// The app has tried to end the workout, or there is no more time to wait for it. Later saves are ordinary
    /// ones. Returns whether no sync is running, so that the extra time can be given back.
    public mutating func workoutEndingIsOver() -> Bool {
        workoutIsEnding = false
        return syncsUnderWay == 0
    }

    // MARK: Syncs

    public mutating func syncStarted() {
        syncsUnderWay += 1
    }

    /// Returns whether it was the last one, so that the extra time can be given back.
    public mutating func syncEnded() -> Bool {
        syncsUnderWay -= 1
        return syncsUnderWay == 0
    }

    /// Whether to try again after a while. `shouldRetry` is `MuseMemory`'s.
    public func retries(shouldRetry: Bool) -> Bool {
        isActive && shouldRetry
    }

    // MARK: Plans

    /// Whether waiting plans may be applied, as far as this knows. After a failure not until the next opening.
    public var mayApply: Bool { isActive && !applyingFailed }

    /// Plans were applied, or that failed. Returns whether there is something to tell the inbox. After a failure
    /// that is only what became of the plans before the failing one.
    public mutating func applied(failed: Bool, hasNewResults: Bool) -> Bool {
        if failed { applyingFailed = true }
        return !failed || hasNewResults
    }
}
