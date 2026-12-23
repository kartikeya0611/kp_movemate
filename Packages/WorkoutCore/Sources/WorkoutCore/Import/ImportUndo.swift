import Foundation
import SwiftData

/// What the most recent history import added, kept so it can be undone.
public struct ImportUndoRecord: Codable, Equatable, Sendable {
    /// When the import happened.
    public var date: Date
    /// The workouts the import created.
    public var workoutIDs: [UUID]
    /// The exercises the import created (library entries that didn't exist before).
    public var createdExerciseIDs: [UUID]
    /// A short line for the Undo row, like `"3 workouts added, 1 new exercise"`.
    public var summary: String

    public init(date: Date, workoutIDs: [UUID], createdExerciseIDs: [UUID], summary: String) {
        self.date = date
        self.workoutIDs = workoutIDs
        self.createdExerciseIDs = createdExerciseIDs
        self.summary = summary
    }
}

/// Remembers the last history import (in `UserDefaults`, not the database, so the schema stays as it is) and reverts it.
/// Only one import is remembered: each new one replaces the last. Plan imports never touch this.
@MainActor
public enum ImportUndo {
    public static let key = "lastHistoryImport"

    /// Remembers `receipt` as the import that can be undone, replacing any earlier one.
    public static func record(_ receipt: ImportReceipt, at date: Date, defaults: UserDefaults) {
        let record = ImportUndoRecord(
            date: date,
            workoutIDs: receipt.workoutIDs,
            createdExerciseIDs: receipt.createdExerciseIDs,
            summary: receipt.summary
        )
        guard let data = try? JSONEncoder().encode(record) else { return }
        defaults.set(data, forKey: key)
    }

    /// The import that can be undone, or `nil` when there isn't one (or the stored data can't be read).
    public static func load(defaults: UserDefaults) -> ImportUndoRecord? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(ImportUndoRecord.self, from: data)
    }

    /// Deletes the listed workouts that still exist and the listed exercises nothing uses any more, saves once,
    /// then forgets the record. Returns how many workouts were removed (0 when there is no record).
    ///
    /// Workouts go together with their exercise slots and sets (the model's cascade rule). Workouts logged in the app
    /// are never listed, so they are untouched. An exercise stays if a set, a workout slot or a plan day still uses it.
    /// If saving fails, `rollback()` puts the store back and the record is kept so the user can try again.
    @discardableResult
    public static func undo(context: ModelContext, defaults: UserDefaults) throws -> Int {
        guard let record = load(defaults: defaults) else { return 0 }
        let doomedIDs = Set(record.workoutIDs)
        let createdIDs = Set(record.createdExerciseIDs)

        do {
            let workouts = try context.fetch(FetchDescriptor<Workout>()).filter { doomedIDs.contains($0.id) }

            // Which exercises will still be used once those workouts are gone? Deletions aren't saved yet,
            // so rows that belong to a doomed workout are left out of the count.
            var usedIDs: Set<UUID> = []
            for set in try context.fetch(FetchDescriptor<WorkoutSet>()) where !isDoomed(set.workout, doomedIDs) {
                if let id = set.exercise?.id { usedIDs.insert(id) }
            }
            for slot in try context.fetch(FetchDescriptor<WorkoutExercise>()) where !isDoomed(slot.workout, doomedIDs) {
                if let id = slot.exercise?.id { usedIDs.insert(id) }
            }
            for planned in try context.fetch(FetchDescriptor<PlanExercise>()) {
                if let id = planned.exercise?.id { usedIDs.insert(id) }
            }
            let unused = try context.fetch(FetchDescriptor<Exercise>()).filter {
                createdIDs.contains($0.id) && !usedIDs.contains($0.id)
            }

            for workout in workouts { context.delete(workout) }
            for exercise in unused { context.delete(exercise) }
            try context.save()
            defaults.removeObject(forKey: key)
            return workouts.count
        } catch {
            context.rollback()
            throw error
        }
    }

    private static func isDoomed(_ workout: Workout?, _ doomedIDs: Set<UUID>) -> Bool {
        guard let workout else { return false }
        return doomedIDs.contains(workout.id)
    }
}
