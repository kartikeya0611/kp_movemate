import Foundation
import SwiftData

/// How a workout stopped being the active one.
enum Ending: String, Codable, Sendable {
    /// Finished, so it is in History (unless the user has deleted it there since).
    case finished
    /// Thrown away with nothing ticked on the phone. The Watch may still hold ticks for it.
    case discardedEmpty
    /// Thrown away with ticked sets: the user meant it.
    case discarded
}

/// A workout that is over, remembered for a while so that ticks still waiting on an offline Watch find their place.
/// Finishing deletes the unticked rows, so `info` is the only copy of them.
struct ClosedWorkout: Codable, Sendable {
    /// The workout as last known, with each row's change times filled in.
    /// All times are the original ones, even if the user has moved the workout in History since (`startShift`).
    var info: WorkoutSnapshot.Info
    let closedAt: Date
    var ending: Ending
}

extension PhoneSync.Record {
    static let maxClosedWorkouts = 3
    static let closedWorkoutLifetime: TimeInterval = 7 * 24 * 60 * 60

    /// Remembers a workout that has just closed. `info` is how it was last seen, `stored` what is in the store now.
    mutating func addClosedWorkout(_ info: WorkoutSnapshot.Info, stored: Workout?, now: Date) {
        let ending: Ending
        // Any stored workout counts as finished without looking at `finishedAt`. That is safe because this one is
        // no longer the unfinished workout, and there is never more than one of those.
        if stored != nil {
            ending = .finished
        } else if info.exercises.contains(where: { $0.rows.contains { $0.completedAt != nil } }) {
            ending = .discarded
        } else {
            ending = .discardedEmpty
        }
        closedWorkouts.append(ClosedWorkout(info: info, closedAt: now, ending: ending))
        closedWorkouts = closedWorkouts.suffix(Self.maxClosedWorkouts)
    }

    mutating func removeExpiredClosedWorkouts(now: Date) {
        closedWorkouts.removeAll { now.timeIntervalSince($0.closedAt) > Self.closedWorkoutLifetime }
    }
}

// MARK: - Late commands

@MainActor
extension ClosedWorkout {
    /// Applies a command that arrived after this workout closed. Does not save.
    /// Only this workout is ever touched, and no rest starts or changes.
    mutating func apply(_ command: WatchCommand, now: Date, in context: ModelContext) throws {
        switch command.action {
        case let .tick(setID, values, valuesChangedAt):
            let ticked = ChangeRules.DatedValues(values: values, changedAt: valuesChangedAt)
            try tick(setID, at: command.madeAt, with: ticked, now: now, in: context)
        case let .edit(setID, values):
            try edit(setID, to: values, at: command.madeAt, now: now, in: context)
        case .setRestEnd, .skipRest:
            break
        }
    }

    /// Changes the numbers of a row. For a row that isn't in the store they are only noted in `info`,
    /// where a tick that brings the row back finds them.
    private mutating func edit(
        _ setID: UUID, to values: SetValues, at editedAt: Date, now: Date, in context: ModelContext
    ) throws {
        guard let place = place(of: setID) else { return }
        let stored = try Self.storedWorkout(info.id, in: context)
        let set = stored?.sets.first { $0.id == setID }
        if let set { noteHistoryEdits(of: set, at: place, shift: startShift(of: stored), now: now) }

        guard ChangeRules.valuesApply(changedAt: editedAt, over: self[place].valuesChangedAt) else { return }
        self[place].values = values
        self[place].valuesChangedAt = editedAt
        set?.values = values
    }

    private mutating func tick(
        _ setID: UUID, at tickedAt: Date, with ticked: ChangeRules.DatedValues, now: Date, in context: ModelContext
    ) throws {
        guard let place = place(of: setID) else { return }
        let stored = try Self.storedWorkout(info.id, in: context)
        // Without a stored workout, only one discarded with nothing ticked may come back.
        guard stored != nil || ending == .discardedEmpty else { return }

        let shift = startShift(of: stored)
        let existing = stored?.sets.first { $0.id == setID }
        if let existing {
            noteHistoryEdits(of: existing, at: place, shift: shift, now: now)
        } else if let stored, wasDeletedInHistory(place, from: stored) {
            PhoneSync.logger.notice("Dropped a late Watch tick of a set deleted in History")
            return
        }

        let slot = info.exercises[place.slot]
        let exercise = try existing?.exercise ?? Self.storedExercise(slot.exerciseID, in: context)
        guard existing != nil || exercise != nil else {
            PhoneSync.logger.notice("Dropped a late Watch tick of an exercise that no longer exists")
            return
        }

        let row = self[place]
        let recorded = ChangeRules.DatedValues(values: row.values, changedAt: row.valuesChangedAt)
        let kind = exercise?.kind ?? .strength
        guard let new = ChangeRules.values(afterTickWith: ticked, madeAt: tickedAt, over: recorded, kind: kind) else {
            PhoneSync.logger.notice("Dropped a late Watch tick of a set with no reps or minutes")
            return
        }
        let result = ChangeRules.tick(completedAt: row.completedAt, changedAt: row.tickChangedAt, madeAt: tickedAt)
        // Nil when the row was unticked on the phone after this tick.
        guard let completedAt = result.completedAt else { return }

        // Everything that can drop the tick is behind us, so from here on rows may be created.
        let storedCompletedAt = completedAt.addingTimeInterval(shift)
        let set: WorkoutSet
        if let existing {
            set = existing
        } else {
            let workout = try stored ?? recreateWorkout(endingAt: storedCompletedAt, in: context)
            set = recreateSet(at: place, of: exercise, in: workout, context: context)
            if let finishedAt = workout.finishedAt, storedCompletedAt > finishedAt {
                WorkoutSession.setEnd(of: workout, to: storedCompletedAt)
            }
        }
        set.values = new.values
        if existing == nil || completedAt != row.completedAt {
            try WorkoutSession.markTicked(set, at: storedCompletedAt)
        }

        self[place].values = new.values
        self[place].valuesChangedAt = new.changedAt
        self[place].completedAt = completedAt
        self[place].tickChangedAt = result.tickChangedAt
    }

    /// How far the user has moved the workout's start in History (`WorkoutSession.setStart`), in seconds.
    /// That moves every stored set and the end too, so times are shifted by this between `info` and the store.
    /// Zero for a workout that isn't stored.
    private func startShift(of stored: Workout?) -> TimeInterval {
        stored?.startedAt.timeIntervalSince(info.startedAt) ?? 0
    }

    /// Records what the user changed in History since, as changed `now`, so an older Watch change doesn't undo it.
    /// Moving the whole workout by `shift` is not a change to its sets.
    private mutating func noteHistoryEdits(of set: WorkoutSet, at place: Place, shift: TimeInterval, now: Date) {
        if set.values != self[place].values {
            self[place].values = set.values
            self[place].valuesChangedAt = now
        }
        let completedAt = set.completedAt?.addingTimeInterval(-shift)
        if !Self.isSameTime(completedAt, self[place].completedAt) {
            self[place].completedAt = completedAt
            self[place].tickChangedAt = now
        }
    }

    /// Whether two times are equal, apart from the tiny rounding that shifting them can cause.
    private static func isSameTime(_ first: Date?, _ second: Date?) -> Bool {
        guard let first, let second else { return first == second }
        return abs(first.timeIntervalSince(second)) < 0.001
    }

    /// Whether the user, rather than `WorkoutSession.finish`, removed a row that `workout` no longer has.
    /// Finishing keeps ticked rows and their exercises, so if one of those is gone, it was deleted in History.
    /// The same goes for an exercise that was replaced by another there, and for the other side of a left/right
    /// pair, since deleting a set deletes both sides.
    private func wasDeletedInHistory(_ place: Place, from workout: Workout) -> Bool {
        if self[place].completedAt != nil { return true }
        let slot = info.exercises[place.slot]
        if let partner = partner(of: self[place], in: slot), partner.completedAt != nil,
           !workout.sets.contains(where: { $0.id == partner.id }) {
            return true
        }
        guard let item = workout.exercises.first(where: { $0.id == slot.id }) else {
            return slot.rows.contains { $0.completedAt != nil }
        }
        return item.exercise?.id != slot.exerciseID
    }

    /// The other side of a left/right pair, matched like `WorkoutSession.deleteSet` does.
    private func partner(of row: WorkoutSnapshot.Row, in slot: WorkoutSnapshot.Slot) -> WorkoutSnapshot.Row? {
        guard let side = row.side else { return nil }
        return slot.rows.first { other in
            other.side != nil && other.side != side && other.setIndex == row.setIndex
                && (other.type == .warmup) == (row.type == .warmup)
        }
    }

    // MARK: - Recreating

    /// Brings back a workout that was discarded with nothing ticked, as a finished one.
    private mutating func recreateWorkout(endingAt end: Date, in context: ModelContext) throws -> Workout {
        let workout = Workout(
            planDay: try Self.storedPlanDay(info.planDayID, in: context),
            title: info.title, startedAt: info.startedAt, source: .app
        )
        workout.id = info.id
        WorkoutSession.setEnd(of: workout, to: end)
        context.insert(workout)
        ending = .finished
        return workout
    }

    /// Brings back a deleted row, unticked, in its old position, along with its exercise slot if that is gone too.
    private func recreateSet(
        at place: Place, of exercise: Exercise?, in workout: Workout, context: ModelContext
    ) -> WorkoutSet {
        let slot = info.exercises[place.slot]
        let row = self[place]
        let item = workout.exercises.first { $0.id == slot.id }
            ?? recreateItem(slot, of: exercise, in: workout, context: context)

        let set = WorkoutSet(
            exercise: exercise, setIndex: row.setIndex, setType: row.type,
            side: row.side, targetRestSeconds: slot.restSeconds
        )
        set.id = row.id
        var rows = item.sortedSets
        let earlierIDs = slot.rows[..<place.row].map(\.id)
        rows.insert(set, at: Self.position(after: earlierIDs, in: rows.map(\.id)))
        context.insert(set)
        set.workoutExercise = item
        set.workout = workout
        for (order, row) in rows.enumerated() {
            row.rowOrder = order
        }
        WorkoutSession.renumber(item)
        return set
    }

    private func recreateItem(
        _ slot: WorkoutSnapshot.Slot, of exercise: Exercise?, in workout: Workout, context: ModelContext
    ) -> WorkoutExercise {
        let item = WorkoutExercise(
            exercise: exercise, sortOrder: slot.sortOrder, targetSets: slot.targetSets,
            repRangeLow: slot.repRangeLow, repRangeHigh: slot.repRangeHigh,
            restSeconds: slot.restSeconds, notes: slot.notes
        )
        item.id = slot.id
        var items = workout.sortedExercises
        let earlierIDs = info.exercises.prefix { $0.id != slot.id }.map(\.id)
        items.insert(item, at: Self.position(after: earlierIDs, in: items.map(\.id)))
        context.insert(item)
        item.workout = workout
        for (order, item) in items.enumerated() {
            item.sortOrder = order
        }
        return item
    }

    /// Where something belongs in `ids`: right after the last of those that used to come before it.
    /// The stored order numbers can't tell, since they are renumbered whenever something is added or deleted.
    private static func position(after earlierIDs: [UUID], in ids: [UUID]) -> Int {
        (ids.lastIndex(where: earlierIDs.contains) ?? -1) + 1
    }

    // MARK: - Finding

    /// Where a row sits in `info`.
    private struct Place {
        let slot: Int
        let row: Int
    }

    /// Nil when the workout had no such row, for example because it was deleted on the phone before the end.
    private func place(of setID: UUID) -> Place? {
        for (slot, exercise) in info.exercises.enumerated() {
            if let row = exercise.rows.firstIndex(where: { $0.id == setID }) {
                return Place(slot: slot, row: row)
            }
        }
        return nil
    }

    private subscript(place: Place) -> WorkoutSnapshot.Row {
        get { info.exercises[place.slot].rows[place.row] }
        set { info.exercises[place.slot].rows[place.row] = newValue }
    }

    static func storedWorkout(_ id: UUID, in context: ModelContext) throws -> Workout? {
        try context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.id == id })).first
    }

    private static func storedExercise(_ id: UUID?, in context: ModelContext) throws -> Exercise? {
        guard let id else { return nil }
        return try context.fetch(FetchDescriptor<Exercise>(predicate: #Predicate { $0.id == id })).first
    }

    private static func storedPlanDay(_ id: UUID?, in context: ModelContext) throws -> PlanDay? {
        guard let id else { return nil }
        return try context.fetch(FetchDescriptor<PlanDay>(predicate: #Predicate { $0.id == id })).first
    }
}
