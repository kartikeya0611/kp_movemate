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

    /// The rest running after `setID` was ticked at `tickedAt`: usually a new one.
    /// `replacing`, the rest running before the tick, is kept when the tick starts no rest (`seconds` is nil),
    /// when the new rest would already be over at `now`, or when `replacing` started after this tick.
    public static func rest(
        afterTickOf setID: UUID, at tickedAt: Date, seconds: Int?, nextLabel: String, owner: RestOwner,
        replacing: RestTimer?, now: Date
    ) -> RestTimer? {
        guard let seconds else { return replacing }
        if let replacing, replacing.startedAt > tickedAt { return replacing }
        let rest = RestTimer(
            setID: setID, startedAt: tickedAt, seconds: seconds, nextLabel: nextLabel, owner: owner
        )
        return rest.isFinished(at: now) ? replacing : rest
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
            result.apply(command, now: now)
        }
        return result
    }

    private mutating func apply(_ command: WatchCommand, now: Date) {
        switch command.action {
        case let .tick(setID, values, valuesChangedAt):
            updateRow(setID) { row in
                if ChangeRules.valuesApply(changedAt: valuesChangedAt, over: row.valuesChangedAt) {
                    row.values = values
                    row.valuesChangedAt = valuesChangedAt
                }
            }
            tick(setID, at: command.madeAt, now: now)

        case let .edit(setID, values):
            updateRow(setID) { row in
                if ChangeRules.valuesApply(changedAt: command.madeAt, over: row.valuesChangedAt) {
                    row.values = values
                    row.valuesChangedAt = command.madeAt
                }
            }

        case let .setRestEnd(setID, endsAt):
            if let rest, rest.setID == setID, rest.changedAt < command.madeAt {
                self.rest = rest.ending(at: endsAt, changedAt: command.madeAt)
            }

        case let .skipRest(setID):
            if let rest, rest.setID == setID, rest.changedAt < command.madeAt {
                self.rest = nil
            }
        }
    }

    private mutating func tick(_ setID: UUID, at tickedAt: Date, now: Date) {
        var restSeconds: Int?
        updateRow(setID) { row in
            let isNewer = ChangeRules.tickApplies(madeAt: tickedAt, over: row.tickChangedAt)
            if let completedAt = row.completedAt {
                // Ticked on both devices: counted once, at the earlier time, and no second rest.
                row.completedAt = min(completedAt, tickedAt)
            } else if isNewer {
                row.completedAt = tickedAt
                restSeconds = row.restAfterTick
            }
            if isNewer {
                row.tickChangedAt = tickedAt
            }
        }
        // Nil seconds (nothing ticked, or a row with no rest) leaves the running rest alone.
        rest = ChangeRules.rest(
            afterTickOf: setID, at: tickedAt, seconds: restSeconds,
            nextLabel: SetQueue.current(in: workout?.exercises ?? [])?.nextLabel ?? "",
            owner: .watch, replacing: rest, now: now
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
