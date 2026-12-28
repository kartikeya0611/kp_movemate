import Foundation
import SwiftData

/// Editing the training plan by hand. Every function that changes data saves straight away.
///
/// Logged workouts and their sets are never changed; a workout only loses its link to a day that is deleted.
/// Editing keeps the days numbered 1…n.
@MainActor
public enum PlanEditor {
    // MARK: Days

    /// Checks a name without saving; returns it trimmed. `day` is the day being renamed, or nil for a new one.
    public static func validName(_ name: String, for day: PlanDay?, in context: ModelContext) throws -> String {
        let trimmed = NameKey.trimmed(name)
        guard !trimmed.isEmpty else { throw PlanEditorError.emptyName }
        let key = NameKey.key(trimmed)
        if let other = try allDays(in: context).first(where: { $0.id != day?.id && NameKey.key($0.name) == key }) {
            throw PlanEditorError.nameTaken(other.name)
        }
        return trimmed
    }

    /// Adds an empty day after all the others.
    @discardableResult
    public static func addDay(named name: String, in context: ModelContext) throws -> PlanDay {
        let name = try validName(name, for: nil, in: context)
        let existing = try allDays(in: context)
        let day = PlanDay(name: name, sortOrder: existing.count + 1, notes: nil)
        try saveOrRollback(in: context) {
            renumber(existing)
            context.insert(day)
        }
        return day
    }

    public static func rename(_ day: PlanDay, to name: String, in context: ModelContext) throws {
        let name = try validName(name, for: day, in: context)
        try saveOrRollback(in: context) {
            day.name = name
        }
    }

    /// `days` is every day, in the new order.
    public static func setDayOrder(_ days: [PlanDay], in context: ModelContext) throws {
        try saveOrRollback(in: context) {
            renumber(days)
        }
    }

    /// Deletes a day with its plan exercises, and closes the gap in the numbering.
    /// Workouts logged from it keep their title, exercises and sets.
    public static func deleteDay(_ day: PlanDay, in context: ModelContext) throws {
        // Everything that can throw is read before the first change.
        let remaining = try allDays(in: context).filter { $0.id != day.id }
        let workouts = try context.fetch(FetchDescriptor<Workout>())
        try saveOrRollback(in: context) {
            removeDay(day, workouts: workouts, in: context)
            renumber(remaining)
        }
    }

    /// How many finished workouts were logged from `day`: the ones History shows. One in progress isn't counted.
    public static func linkedWorkoutCount(_ day: PlanDay, in context: ModelContext) throws -> Int {
        try context.fetch(FetchDescriptor<Workout>()).count { $0.planDay?.id == day.id && $0.finishedAt != nil }
    }

    /// Clears the workouts' link to `day`, then deletes it. Doesn't save or renumber. Shared with the importer.
    static func removeDay(_ day: PlanDay, workouts: [Workout], in context: ModelContext) {
        // `Workout.planDay` has no inverse, so SwiftData won't clear it for us.
        for workout in workouts where workout.planDay?.id == day.id {
            workout.planDay = nil
        }
        context.delete(day)   // its plan exercises go with it (cascade)
    }

    // MARK: Saving

    /// Runs `change` and saves once. If either fails, the store is put back as it was, so there is never half an edit.
    /// Not tied to the main actor, for `BackupRestorer`, which also writes to a temporary store off it.
    nonisolated static func saveOrRollback(in context: ModelContext, _ change: () throws -> Void) throws {
        // Edits still waiting are saved first, so a rollback can't lose them.
        if context.hasChanges { try context.save() }
        do {
            try change()
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    // MARK: Helpers

    /// Every day, in the order the app shows them.
    private static func allDays(in context: ModelContext) throws -> [PlanDay] {
        PlanImporter.inPlanOrder(try context.fetch(FetchDescriptor<PlanDay>()))
    }

    /// Numbers `days` 1…n in the order given.
    private static func renumber(_ days: [PlanDay]) {
        for (index, day) in days.enumerated() {
            day.sortOrder = index + 1
        }
    }
}
