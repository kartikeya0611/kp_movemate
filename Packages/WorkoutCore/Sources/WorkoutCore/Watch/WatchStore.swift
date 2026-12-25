import Foundation
import Observation

/// Passes the Watch's commands to the phone (Watch Connectivity in the app, a fake in tests).
@MainActor
public protocol CommandSending: AnyObject {
    var isPhoneReachable: Bool { get }
    /// Gets every unconfirmed command each time, in any order, so the same one may come more than once.
    func send(_ commands: [WatchCommand])
}

/// The Watch's own "Rest over" alert (a local notification in the app, a fake in tests).
@MainActor
public protocol RestAlerting: AnyObject {
    /// Replaces the alert scheduled before, if any.
    func schedule(at date: Date, body: String)
    func cancel()
}

/// What the Watch shows.
public enum WatchScreen: Equatable {
    case noWorkout
    case allDone
    case set(QueuedSet, next: QueuedSet?)
    /// `next` is the set to do after this rest.
    case rest(RestTimer, next: QueuedSet?)
}

/// The Watch app's state and everything the user can do there.
///
/// It keeps the phone's last snapshot plus the Watch's own changes, and shows the two combined, so every action
/// is visible at once and works offline. A change is kept until a snapshot says the phone has applied it.
@Observable @MainActor
public final class WatchStore {
    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private let sender: any CommandSending
    @ObservationIgnored private let alerts: any RestAlerting
    private var state: SavedState
    /// Copied from `sender`, so the screen updates when it changes.
    private var isPhoneReachable: Bool
    /// When a set was last ticked here since the app opened.
    @ObservationIgnored private var lastTickAt: Date?
    /// How long the phone may take to confirm a command before the Watch counts as offline.
    private static let confirmationLimit: TimeInterval = 5

    /// Opens the state saved in `fileURL`, if any. Nothing is sent until `resend` or the next action.
    public init(fileURL: URL, sender: any CommandSending, alerts: any RestAlerting) {
        self.fileURL = fileURL
        self.sender = sender
        self.alerts = alerts
        self.isPhoneReachable = sender.isPhoneReachable
        self.state = SavedState.load(from: fileURL)
        // Edits the app had no time to send before it was closed.
        state.queueDrafts()
    }

    // MARK: - What to show

    public func screen(at date: Date) -> WatchScreen {
        guard let snapshot = shown(at: date), let workout = snapshot.workout else { return .noWorkout }
        let current = SetQueue.current(in: workout.exercises)
        if let rest = snapshot.rest { return .rest(rest, next: current) }
        guard let current else { return .allDone }
        return .set(current, next: SetQueue.next(in: workout.exercises))
    }

    /// Whether the current set has the numbers a tick needs.
    public var canTick: Bool {
        // The date only matters for the rest, which isn't used here.
        guard let workout = shown(at: .distantPast)?.workout,
              let current = SetQueue.current(in: workout.exercises)
        else { return false }
        return current.row.values.canTick(as: current.slot.kind)
    }

    /// Whether to show "phone not connected": it can't be reached, or has left a command unconfirmed for over 5 s.
    public func isOffline(at date: Date) -> Bool {
        !isPhoneReachable || state.queue.contains { date.timeIntervalSince($0.madeAt) > Self.confirmationLimit }
    }

    /// The next time after `date` when `screen` or `isOffline` changes by itself, or nil if neither will:
    /// the rest ends, or a command has waited too long for the phone. Redraw just after it.
    public func nextChange(after date: Date) -> Date? {
        let restEnd = shown(at: date)?.rest?.endsAt
        let offlineAt = state.queue.map(\.madeAt).min()?.addingTimeInterval(Self.confirmationLimit)
        return [restEnd, offlineAt].compactMap(\.self).filter { $0 > date }.min()
    }

    /// When a number or the rest was last changed without being sent yet, or nil if everything was sent.
    /// Call `flushEdits` about 1 s after this.
    public var lastUnsentEditAt: Date? { state.drafts.last?.madeAt }

    /// The phone's last snapshot with the Watch's own changes on top.
    func shown(at date: Date) -> WorkoutSnapshot? {
        state.snapshot?.overlaying(state.queue + state.drafts, now: date)
    }

    /// Commands the phone hasn't confirmed yet.
    var unsent: [WatchCommand] { state.queue }

    // MARK: - What the user does

    /// Ticks `setID` with the numbers shown. Does nothing if that isn't the set on the set screen,
    /// or if its numbers are missing.
    /// A tick less than 1 s after the last one is ignored too. After a left side, a drop set or cardio the next set
    /// appears at once, without a rest, so an accidental second tap would tick that one.
    public func tick(_ setID: UUID, now: Date) {
        guard case let .set(current, _) = screen(at: now), current.row.id == setID,
              current.row.values.canTick(as: current.slot.kind)
        else { return }
        if let lastTickAt, (0..<1).contains(now.timeIntervalSince(lastTickAt)) { return }
        lastTickAt = now
        let action = WatchCommand.Action.tick(
            setID: setID, values: current.row.values, valuesChangedAt: unconfirmedEditTime(of: current.row)
        )
        // The tick carries this set's numbers itself.
        state.drafts.removeAll { $0.action.isEdit(of: setID) }
        state.queueDrafts()
        queue(action, now: now)
    }

    /// Changes a number of `setID`. Does nothing if that isn't the set on the set screen.
    /// Shown at once, sent by `flushEdits` or with the tick.
    public func turn(_ field: ValueField, steps: Int, for setID: UUID, now: Date) {
        guard case let .set(current, _) = screen(at: now), current.row.id == setID else { return }
        let values = current.row.values.turning(field, steps: steps, repRangeLow: current.slot.repRangeLow)
        guard values != current.row.values else { return }
        draft(.edit(setID: current.row.id, values: values), now: now)
    }

    /// Lengthens the running rest, or shortens it with a negative number, but never to before `now`.
    /// Shown at once, sent by `flushEdits` or with the next tick.
    public func changeRest(by seconds: Int, now: Date) {
        guard let rest = shown(at: now)?.rest else { return }
        let changed = rest.adding(seconds: seconds, now: now)
        draft(.setRestEnd(setID: rest.setID, endsAt: changed.endsAt), now: now)
    }

    /// Ends the running rest.
    public func skipRest(now: Date) {
        guard let rest = shown(at: now)?.rest else { return }
        // A time change that wasn't sent yet no longer matters.
        state.drafts.removeAll { $0.action.isTimeChange(of: rest.setID) }
        queue(.skipRest(setID: rest.setID), now: now)
    }

    /// Sends the changes made by `turn` and `changeRest`. Call about 1 s after the last one.
    public func flushEdits(now: Date) {
        guard !state.drafts.isEmpty else { return }
        state.queueDrafts()
        stateChanged(now: now)
        resend()
    }

    // MARK: - What the phone does

    /// Takes in a snapshot from the phone. One older than the last, or in an unknown format, is ignored.
    public func receive(_ snapshot: WorkoutSnapshot, now: Date) {
        guard snapshot.version == WorkoutSnapshot.currentVersion else {
            Self.logger.error("Ignored a snapshot of unknown version \(snapshot.version)")
            return
        }
        if let held = state.snapshot, snapshot.revision < held.revision { return }
        let lastKnownRest = restKnownToPhone(asOf: snapshot)
        state.snapshot = snapshot
        // Time added here just before the end needs the finished rest to build on. It isn't shown by itself.
        state.snapshot?.rest = ChangeRules.latestRest(current: snapshot.rest, lastKnown: lastKnownRest, now: now)
        state.queue.removeAll { snapshot.appliedCommandIDs.contains($0.id) }
        if let setID = state.lostTimeChangeSetID, !state.queue.contains(where: { $0.action.isTimeChange(of: setID) }) {
            state.lostTimeChangeSetID = nil
        }
        stateChanged(now: now)
    }

    /// Call when the phone comes within reach or leaves it. Unconfirmed commands are sent again when it is back.
    public func phoneReachabilityChanged(now: Date) {
        let wasReachable = isPhoneReachable
        isPhoneReachable = sender.isPhoneReachable
        stateChanged(now: now)
        if isPhoneReachable, !wasReachable {
            resend()
        }
    }

    /// Call when a live message with `commands` didn't reach the phone. If it moved the end of the running rest,
    /// the phone may announce that rest at the old time, so the Watch announces the new one until it is confirmed.
    public func liveSendFailed(_ commands: [WatchCommand], now: Date) {
        guard let rest = shown(at: now)?.rest else { return }
        // One the phone has confirmed since, or that a newer change replaced, no longer matters.
        let isTimeChangeLost = state.queue.contains { queued in
            queued.action.isTimeChange(of: rest.setID) && commands.contains { $0.id == queued.id }
        }
        guard isTimeChangeLost else { return }
        state.lostTimeChangeSetID = rest.setID
        stateChanged(now: now)
    }

    /// Sends every unconfirmed command again. Safe at any time: the phone applies each one once.
    public func resend() {
        guard !state.queue.isEmpty else { return }
        sender.send(state.queue)
    }

    // MARK: - Helpers

    /// The rest as last known before `snapshot` arrived, without time changes the phone hasn't applied:
    /// it may have let the rest end without them. Nil if `snapshot` is about another workout.
    private func restKnownToPhone(asOf snapshot: WorkoutSnapshot) -> RestTimer? {
        guard let held = state.snapshot, held.workout?.id == snapshot.workout?.id else { return nil }
        let commands = state.queue.filter { command in
            if case .setRestEnd = command.action { return snapshot.appliedCommandIDs.contains(command.id) }
            return true
        }
        // The distant past, so a rest that has run out isn't left out.
        return held.overlaying(commands, now: .distantPast).rest
    }

    /// Shows a change without sending it yet. It replaces an earlier draft of the same thing.
    private func draft(_ action: WatchCommand.Action, now: Date) {
        guard let command = makeCommand(action, now: now) else { return }
        state.drafts.add(command)
        stateChanged(now: now)
    }

    /// Shows a change and sends it.
    private func queue(_ action: WatchCommand.Action, now: Date) {
        guard let command = makeCommand(action, now: now) else { return }
        state.queue.add(command)
        stateChanged(now: now)
        resend()
    }

    private func makeCommand(_ action: WatchCommand.Action, now: Date) -> WatchCommand? {
        guard let workoutID = state.snapshot?.workout?.id else { return nil }
        return WatchCommand(id: UUID(), workoutID: workoutID, madeAt: now, action: action)
    }

    /// When the numbers shown in `row` were turned here, or nil if they are the phone's.
    private func unconfirmedEditTime(of row: WorkoutSnapshot.Row) -> Date? {
        (state.queue + state.drafts)
            .last { $0.action.isEdit(of: row.id) && $0.madeAt == row.valuesChangedAt }?
            .madeAt
    }

    /// Call after every change, before sending: saves the state and moves the "Rest over" alert if needed.
    private func stateChanged(now: Date) {
        let rest = shown(at: now)?.rest
        let oldAlertTime = state.alertTime
        let newAlertTime = alertTime(for: rest, now: now)
        state.alertTime = newAlertTime
        state.save(to: fileURL)

        guard newAlertTime != oldAlertTime else { return }
        if let rest, let newAlertTime {
            alerts.schedule(at: newAlertTime, body: rest.alertBody)
        } else if let oldAlertTime, oldAlertTime > now {
            // One that is already due is left alone: cancelling it could beat a slightly late delivery.
            alerts.cancel()
        }
    }

    private func alertTime(for rest: RestTimer?, now: Date) -> Date? {
        let hasUnconfirmedTimeChange = (state.queue + state.drafts).contains { command in
            guard let rest else { return false }
            return command.action.isTimeChange(of: rest.setID) && command.madeAt == rest.changedAt
        }
        // To the phone, a lost change is the same as being out of reach.
        let isTimeChangeLost = hasUnconfirmedTimeChange && state.lostTimeChangeSetID == rest?.setID
        return AlertPolicy.alertTime(
            on: .watch, rest: rest, peerReachable: isPhoneReachable && !isTimeChangeLost,
            hasUnconfirmedTimeChange: hasUnconfirmedTimeChange, now: now
        )
    }
}
