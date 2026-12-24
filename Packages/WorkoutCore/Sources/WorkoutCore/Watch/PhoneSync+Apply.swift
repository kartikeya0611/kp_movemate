import Foundation
import SwiftData

extension PhoneSync {
    /// Applies the Watch's `commands` in the order they were made, whatever order they arrive in, and returns
    /// the snapshot to answer with. It lists every command as applied, even one that changed nothing.
    ///
    /// All changes are saved together. If that fails nothing is applied or recorded, so the Watch sends them again.
    /// The result matches what the Watch already shows (`WorkoutSnapshot.overlaying`).
    public func receive(_ commands: [WatchCommand], now: Date) throws -> WorkoutSnapshot {
        isReceiving = true
        defer { isReceiving = false }

        // Numbers still being typed on the phone are saved first, so undoing a failed batch can't lose them.
        try context.save()
        let workout = try WorkoutSession.unfinished(in: context)
        var batch = Batch(workout: workout, record: record, rest: rest.timer)
        batch.record.notePhoneChanges(in: workout.map(SnapshotBuilder.info), now: now)

        let newRest: RestTimer?
        do {
            for command in commands.sorted(by: { $0.madeAt < $1.madeAt })
            where !batch.record.appliedCommandIDs.contains(command.id) {
                try batch.apply(command)
                batch.record.addAppliedCommand(command.id)
            }
            // Judged only now, so that a later command could first extend a rest.
            newRest = ChangeRules.running(batch.rest, at: now)
            batch.record.info = workout.map(SnapshotBuilder.info)
            batch.record.rest = newRest
            batch.record.advanceRevision(now: now)
            // The save comes last of the steps that can fail.
            let encoded = try JSONEncoder().encode(batch.record)
            try context.save()
            store(batch.record, encoded: encoded)
        } catch {
            context.rollback()
            throw error
        }

        // A rest that simply ran out is left alone: replacing it would cancel its "Rest over" notification.
        if newRest != ChangeRules.running(rest.timer, at: now) {
            rest.replace(with: newRest)
        }
        return record.snapshot
    }
}

/// The commands of one `receive`, applied to the workout but not saved yet.
@MainActor
private struct Batch {
    let workout: Workout?
    var record: PhoneSync.Record
    /// The rest so far. It may already be over; that is judged once the whole batch is in.
    var rest: RestTimer?

    /// Applies one command. One for another workout, or for a set deleted on the phone, changes nothing.
    mutating func apply(_ command: WatchCommand) throws {
        guard let workout, command.workoutID == workout.id else { return }
        switch command.action {
        case let .tick(setID, values, valuesChangedAt):
            guard let set = workout.sets.first(where: { $0.id == setID }) else { return }
            try tick(set, in: workout, at: command.madeAt, values: values, valuesChangedAt: valuesChangedAt)

        case let .edit(setID, values):
            guard let set = workout.sets.first(where: { $0.id == setID }) else { return }
            changeValues(of: set, to: values, changedAt: command.madeAt)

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

    private mutating func tick(
        _ set: WorkoutSet, in workout: Workout, at tickedAt: Date, values: SetValues, valuesChangedAt: Date?
    ) throws {
        let oldValues = set.values
        let oldChanges = record.changes[set.id]
        changeValues(of: set, to: values, changedAt: valuesChangedAt)
        guard WorkoutSession.canTick(set) else {
            set.values = oldValues
            record.changes[set.id] = oldChanges
            PhoneSync.logger.notice("Dropped a Watch tick of a set with no reps or minutes")
            return
        }

        let result = ChangeRules.tick(
            completedAt: set.completedAt, changedAt: record.changes[set.id]?.tickChangedAt, madeAt: tickedAt
        )
        if let completedAt = result.completedAt, completedAt != set.completedAt {
            try WorkoutSession.markTicked(set, at: completedAt)
        }
        record.changes[set.id, default: .init()].tickChangedAt = result.tickChangedAt

        rest = ChangeRules.rest(
            afterTickOf: set.id, at: tickedAt,
            seconds: result.startsRest ? RestRules.restSeconds(afterTicking: set) : nil,
            nextLabel: SetQueue.current(in: SnapshotBuilder.info(for: workout).exercises)?.nextLabel ?? "",
            owner: .watch, replacing: rest
        )
    }

    /// Takes the Watch's numbers, unless the set's were changed later than `changedAt`.
    private mutating func changeValues(of set: WorkoutSet, to values: SetValues, changedAt: Date?) {
        guard ChangeRules.valuesApply(changedAt: changedAt, over: record.changes[set.id]?.valuesChangedAt) else {
            return
        }
        set.values = values
        record.changes[set.id, default: .init()].valuesChangedAt = changedAt
    }
}
