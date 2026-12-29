import Foundation
import SwiftData

/// Loads a plan file into SwiftData. The writing itself is in `PlanImporter+Apply.swift`.
@MainActor
public enum PlanImporter {
    /// Seeds the plan on first launch. Does nothing (returns `false`) if any plan day already exists,
    /// so the user's edits and later Muse updates are never overwritten.
    /// Validates the whole file before inserting anything, then writes it with `apply`, like any other plan import.
    @discardableResult
    public static func seedIfEmpty(context: ModelContext, planData: Data) throws -> Bool {
        let file = try PlanFile.decode(from: planData)
        // Fetched, not counted: right after a save that failed to delete the days, SwiftData's first count is wrong
        // (0, say) though they are all there, and the plan would be loaded a second time.
        var anyDay = FetchDescriptor<PlanDay>()
        anyDay.fetchLimit = 1
        guard try context.fetch(anyDay).isEmpty else { return false }

        // The first entry of a name wins, as in `apply`. Every exercise a day uses must be in the file's list.
        var listed: Set<String> = []
        for dto in file.exercises { listed.insert(NameKey.key(dto.name)) }
        for day in file.planDays {
            for item in day.exercises where !listed.contains(NameKey.key(item.exercise)) {
                throw PlanImportError.unknownExercise(name: item.exercise, day: day.name)
            }
        }

        // The store is empty of days, so everything is new except exercises already there (for example from
        // imported history); `apply` reuses those by name so one name never becomes two rows.
        try apply(
            file,
            source: ImportSource(json: String(decoding: planData, as: UTF8.self), lineOffset: 0),
            removingMissingDays: false,
            context: context)
        return true
    }
}
