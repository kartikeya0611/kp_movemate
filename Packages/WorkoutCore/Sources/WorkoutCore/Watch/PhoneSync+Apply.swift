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
        var batch = Batch(
            workout: workout,
            record: try updatedRecord(active: workout.map(SnapshotBuilder.info), now: now),
            rest: latestRest(now: now)
        )

        let newRest: RestTimer?
        do {
            for command in commands.sorted(by: { $0.madeAt < $1.madeAt })
            where !batch.record.appliedCommandIDs.contains(command.id) {
                try batch.apply(command, now: now, in: context)
                batch.record.addAppliedCommand(command.id)
            }
            // Judged only now, so that a later command could first extend a rest.
            newRest = ChangeRules.running(batch.rest, at: now)
            batch.record.info = workout.map(SnapshotBuilder.info)
            batch.record.rest = batch.rest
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
        return record.snapshot(now: now)
    }
}

/// The commands of one `receive`, applied to the workouts but not saved yet.
@MainActor
private struct Batch {
    /// The active workout.
    let workout: Workout?
    var record: PhoneSync.Record
    /// The rest so far. It may already be over; that is judged once the whole batch is in.
    var rest: RestTimer?

    /// Applies one command. One for a set deleted on the phone, or for a workout that is neither active
    /// nor closed recently, changes nothing.
    mutating func apply(_ command: WatchCommand, now: Date, in context: ModelContext) throws {
        guard let workout, command.workoutID == workout.id else {
            if let index = record.closedWorkouts.firstIndex(where: { $0.info.id == command.workoutID }) {
                try record.closedWorkouts[index].apply(command, now: now, in: context)
            }
            return
        }
        switch command.action {
        case let .tick(setID, values, valuesChangedAt):
            guard let set = workout.sets.first(where: { $0.id == setID }) else { return }
            try tick(set, in: workout, at: command.madeAt, with: .init(values: values, changedAt: valuesChangedAt))

        case let .edit(setID, values):
            guard let set = workout.sets.first(where: { $0.id == setID }) else { return }
            let recordedAt = record.changes[set.id]?.valuesChangedAt
            if ChangeRules.valuesApply(changedAt: command.madeAt, over: recordedAt) {
                set.values = values
                record.changes[set.id, default: .init()].valuesChangedAt = command.madeAt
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

    private mutating func tick(
        _ set: WorkoutSet, in workout: Workout, at tickedAt: Date, with ticked: ChangeRules.DatedValues
    ) throws {
        let recorded = ChangeRules.DatedValues(
            values: set.values, changedAt: record.changes[set.id]?.valuesChangedAt
        )
        let kind = set.exercise?.kind ?? .strength
        guard let new = ChangeRules.values(afterTickWith: ticked, madeAt: tickedAt, over: recorded, kind: kind) else {
            PhoneSync.logger.notice("Dropped a Watch tick of a set with no reps or minutes")
            return
        }
        set.values = new.values
        record.changes[set.id, default: .init()].valuesChangedAt = new.changedAt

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
}
