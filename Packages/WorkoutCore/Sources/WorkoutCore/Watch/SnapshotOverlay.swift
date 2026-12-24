import Foundation

/// Decides which change wins. The phone and the Watch both use these, so they always agree.
public enum ChangeRules {
    /// Whether numbers changed at `changedAt` replace numbers recorded as changed at `recorded`.
    /// A nil `changedAt` means the numbers were never touched, so they replace nothing.
    public static func valuesApply(changedAt: Date?, over recorded: Date?) -> Bool {
        guard let changedAt else { return false }
        guard let recorded else { return true }
        return changedAt > recorded
    }

    /// Whether a tick made at `madeAt` is newer than the tick change recorded at `recorded`.
    public static func tickApplies(madeAt: Date, over recorded: Date?) -> Bool {
        guard let recorded else { return true }
        return madeAt > recorded
    }

    /// What a tick does to a row.
    public struct TickResult: Equatable, Sendable {
        public let completedAt: Date?
        public let tickChangedAt: Date?
        public let startsRest: Bool
    }

    /// A tick made at `madeAt` on a row ticked at `completedAt` (nil if unticked), whose tick last changed
    /// at `changedAt`. A row ticked on both devices counts once, at the earlier time, and starts no second rest.
    /// A tick older than a later untick changes nothing.
    public static func tick(completedAt: Date?, changedAt: Date?, madeAt: Date) -> TickResult {
        let isNewer = tickApplies(madeAt: madeAt, over: changedAt)
        let newChangedAt = isNewer ? madeAt : changedAt
        if let completedAt {
            return TickResult(completedAt: min(completedAt, madeAt), tickChangedAt: newChangedAt, startsRest: false)
        }
        return TickResult(completedAt: isNewer ? madeAt : nil, tickChangedAt: newChangedAt, startsRest: isNewer)
    }

    /// The rest after `setID` was ticked at `tickedAt`: usually a new one, even if it is already over,
    /// since a later change may still extend it. Ask `running(_:at:)` once all changes are in.
    /// `replacing`, the rest before the tick, is kept when the tick starts no rest (`seconds` is nil)
    /// or when `replacing` started after this tick.
    public static func rest(
        afterTickOf setID: UUID, at tickedAt: Date, seconds: Int?, nextLabel: String, owner: RestOwner,
        replacing: RestTimer?
    ) -> RestTimer? {
        guard let seconds else { return replacing }
        if let replacing, replacing.startedAt > tickedAt { return replacing }
        return RestTimer(setID: setID, startedAt: tickedAt, seconds: seconds, nextLabel: nextLabel, owner: owner)
    }

    /// Whether a rest change (a new end, or a skip) made at `madeAt` for the rest of `setID` applies to `rest`:
    /// it must be that set's rest, and not changed since.
    public static func restChangeApplies(to rest: RestTimer?, setID: UUID, madeAt: Date) -> Bool {
        guard let rest, rest.setID == setID else { return false }
        return madeAt > rest.changedAt
    }

    /// `rest` if it is still running at `now`, otherwise nil.
    public static func running(_ rest: RestTimer?, at now: Date) -> RestTimer? {
        guard let rest, !rest.isFinished(at: now) else { return nil }
        return rest
    }
}

extension WorkoutSnapshot {
    /// This snapshot with the Watch's unsent `commands` applied, oldest first: what the Watch shows.
    /// Commands the phone has already applied, or for another workout or an unknown set, change nothing.
    public func overlaying(_ commands: [WatchCommand], now: Date) -> WorkoutSnapshot {
        var result = self
        for command in commands.sorted(by: { $0.madeAt < $1.madeAt }) {
            guard command.workoutID == result.workout?.id,
                  !appliedCommandIDs.contains(command.id)
            else { continue }
            result.apply(command)
        }
        // Judged only now, so that a later command could first extend a rest.
        result.rest = ChangeRules.running(result.rest, at: now)
        return result
    }

    private mutating func apply(_ command: WatchCommand) {
        switch command.action {
        case let .tick(setID, values, valuesChangedAt):
            updateRow(setID) { row in
                if ChangeRules.valuesApply(changedAt: valuesChangedAt, over: row.valuesChangedAt) {
                    row.values = values
                    row.valuesChangedAt = valuesChangedAt
                }
            }
            tick(setID, at: command.madeAt)

        case let .edit(setID, values):
            updateRow(setID) { row in
                if ChangeRules.valuesApply(changedAt: command.madeAt, over: row.valuesChangedAt) {
                    row.values = values
                    row.valuesChangedAt = command.madeAt
                }
            }

        case let .setRestEnd(setID, endsAt):
            if ChangeRules.restChangeApplies(to: rest, setID: setID, madeAt: command.madeAt) {
                rest = rest?.ending(at: endsAt, changedAt: command.madeAt)
            }

        case let .skipRest(setID):
            if ChangeRules.restChangeApplies(to: rest, setID: setID, madeAt: command.madeAt) {
                rest = nil
            }
        }
    }

    private mutating func tick(_ setID: UUID, at tickedAt: Date) {
        var restSeconds: Int?
        updateRow(setID) { row in
            let result = ChangeRules.tick(completedAt: row.completedAt, changedAt: row.tickChangedAt, madeAt: tickedAt)
            row.completedAt = result.completedAt
            row.tickChangedAt = result.tickChangedAt
            if result.startsRest {
                restSeconds = row.restAfterTick
            }
        }
        // Nil seconds (nothing ticked, or a row with no rest) leaves the running rest alone.
        rest = ChangeRules.rest(
            afterTickOf: setID, at: tickedAt, seconds: restSeconds,
            nextLabel: SetQueue.current(in: workout?.exercises ?? [])?.nextLabel ?? "",
            owner: .watch, replacing: rest
        )
    }

    /// Changes the row with this id, if the workout has one.
    private mutating func updateRow(_ setID: UUID, _ change: (inout Row) -> Void) {
        guard var exercises = workout?.exercises else { return }
        for slot in exercises.indices {
            guard let row = exercises[slot].rows.firstIndex(where: { $0.id == setID }) else { continue }
            change(&exercises[slot].rows[row])
            workout?.exercises = exercises
            return
        }
    }
}
