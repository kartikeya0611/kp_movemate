import Foundation
import SwiftData

extension PlanImporter {
    /// A plan file lined up against what is on the phone. Both the preview and the apply step
    /// start from this, so they always agree about what a file means. It reads the store and changes nothing.
    struct PlanMatch {
        /// A day from the file with the phone's day of the same name, when there is one.
        struct Day {
            let dto: PlanDayDTO
            /// Where the day sits in the file's `planDays` (for error messages).
            let fileIndex: Int
            let existing: PlanDay?
        }

        /// An exercise from the file's library list with the phone's exercise of the same name, when there is one.
        struct LibraryEntry {
            let dto: ExerciseDTO
            let existing: Exercise?
        }

        /// The days to use, in file order. A name that appears twice keeps its first day only.
        var days: [Day] = []
        /// The library entries to use, in file order. A name that appears twice keeps its first entry only.
        var libraryEntries: [LibraryEntry] = []
        /// Days on the phone that the file doesn't mention, in plan order.
        var missingDays: [PlanDay] = []
        /// Duplicates that are ignored, worded for the preview.
        var skipped: [String] = []
    }

    /// Lines `file` up against the store and checks every day exercise can be found, either in the
    /// file's own `exercises` list or already in the library. Throws an `ImportError` with a line for the
    /// first one that can't; other fetch problems are thrown as they come.
    static func match(_ file: PlanFile, source: ImportSource, context: ModelContext) throws -> PlanMatch {
        var match = PlanMatch()

        // The first row of a name wins, in the store as in the file.
        var storedExercises: [String: Exercise] = [:]
        for exercise in try context.fetch(FetchDescriptor<Exercise>()) {
            let key = NameKey.key(exercise.name)
            if storedExercises[key] == nil { storedExercises[key] = exercise }
        }
        let storedDays = inPlanOrder(try context.fetch(FetchDescriptor<PlanDay>()))
        var storedDaysByName: [String: PlanDay] = [:]
        for day in storedDays {
            let key = NameKey.key(day.name)
            if storedDaysByName[key] == nil { storedDaysByName[key] = day }
        }

        var seenDays: Set<String> = []
        for (index, dto) in file.planDays.enumerated() {
            let key = NameKey.key(dto.name)
            guard seenDays.insert(key).inserted else {
                match.skipped.append("Second '\(NameKey.trimmed(dto.name))' in the file")
                continue
            }
            match.days.append(.init(dto: dto, fileIndex: index, existing: storedDaysByName[key]))
        }

        var seenExercises: Set<String> = []
        for dto in file.exercises {
            let key = NameKey.key(dto.name)
            guard seenExercises.insert(key).inserted else {
                match.skipped.append("Second '\(NameKey.trimmed(dto.name))' in the file")
                continue
            }
            match.libraryEntries.append(.init(dto: dto, existing: storedExercises[key]))
        }

        // Only days that will be used are checked; a skipped duplicate day can't cause an error.
        for day in match.days {
            for (itemIndex, item) in day.dto.exercises.enumerated() {
                let key = NameKey.key(item.exercise)
                guard !seenExercises.contains(key), storedExercises[key] == nil else { continue }
                throw source.error(
                    field: "planDays[\(day.fileIndex)].exercises[\(itemIndex)].exercise",
                    reason: "'\(NameKey.trimmed(item.exercise))' isn't in this file's exercises list or in your exercise library.")
            }
        }

        match.missingDays = storedDays.filter { !seenDays.contains(NameKey.key($0.name)) }
        return match
    }

    /// The days in the order the plan shows them. The Plan tab and the import preview both use this,
    /// so the order a preview promises is the order on screen.
    public static func inPlanOrder(_ days: [PlanDay]) -> [PlanDay] {
        days.sorted { orderedBefore($0.sortOrder, $0.name, $1.sortOrder, $1.name) }
    }

    /// Days sort by `sortOrder`, then by name, because a one-day file can reuse a number another day has.
    static func orderedBefore(_ orderA: Int, _ nameA: String, _ orderB: Int, _ nameB: String) -> Bool {
        if orderA != orderB { return orderA < orderB }
        return nameA.localizedCaseInsensitiveCompare(nameB) == .orderedAscending
    }
}
