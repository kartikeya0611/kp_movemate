import Foundation
import SwiftData

extension PlanImporter {
    /// Writes a plan file to the store and returns a sentence for the confirmation, like
    /// `"Plan updated: 1 day changed, 2 exercises added"`.
    ///
    /// The file is lined up with `match`, the same step the preview uses, so what the user saw is what happens.
    /// Nothing is saved until every change is made, and then it is saved once. If anything fails after the
    /// first change, `rollback()` puts the store back as it was, so a bad import never leaves half a plan.
    ///
    /// - A day in the file replaces the day of the same name: its exercise rows are deleted and made again.
    /// - Exercises in the file update the library entry of the same name or are added. Exercises are never deleted,
    ///   and `demoVideoName` is never touched.
    /// - With `removingMissingDays`, days the file doesn't mention are deleted. Workouts that pointed at one keep
    ///   their title and sets but lose the link (`Workout.planDay` has no inverse, so that is done here by hand).
    ///   It is ignored for a file with no days, which would otherwise delete the whole plan with no undo.
    /// - Workouts, their exercises and their sets are never changed otherwise.
    @discardableResult
    public static func apply(
        _ file: PlanFile,
        source: ImportSource,
        removingMissingDays: Bool,
        context: ModelContext
    ) throws -> String {
        // Everything that can fail on the file's content, and everything the message needs, happens before the first change.
        let match = try match(file, source: source, context: context)
        let summary = try preview(of: match, context: context)
        let removing = removingMissingDays && !file.planDays.isEmpty
        var exercisesByName: [String: Exercise] = [:]
        for stored in try context.fetch(FetchDescriptor<Exercise>()) {
            let key = NameKey.key(stored.name)
            if exercisesByName[key] == nil { exercisesByName[key] = stored }
        }
        let workouts = removing && !match.missingDays.isEmpty
            ? try context.fetch(FetchDescriptor<Workout>()) : []

        do {
            // Library first, so the days can point at new exercises.
            for entry in match.libraryEntries {
                if let existing = entry.existing {
                    // The name and the demo video stay as they are.
                    existing.primaryMuscles = entry.dto.primaryMuscles.map(NameKey.trimmed)
                    existing.equipment = entry.dto.equipment
                    existing.formCues = entry.dto.formCues
                    existing.isUnilateral = entry.dto.isUnilateral
                    existing.defaultRestSeconds = entry.dto.defaultRestSeconds
                } else {
                    let exercise = Exercise(
                        name: NameKey.trimmed(entry.dto.name),
                        primaryMuscles: entry.dto.primaryMuscles.map(NameKey.trimmed),
                        equipment: entry.dto.equipment,
                        formCues: entry.dto.formCues,
                        isUnilateral: entry.dto.isUnilateral,
                        defaultRestSeconds: entry.dto.defaultRestSeconds
                    )
                    context.insert(exercise)
                    exercisesByName[NameKey.key(entry.dto.name)] = exercise
                }
            }

            for item in match.days {
                let day: PlanDay
                if let existing = item.existing {
                    day = existing
                    day.sortOrder = item.dto.sortOrder
                    day.notes = item.dto.notes
                    for old in day.exercises { context.delete(old) }
                    day.exercises = []
                } else {
                    day = PlanDay(name: NameKey.trimmed(item.dto.name), sortOrder: item.dto.sortOrder, notes: item.dto.notes)
                    context.insert(day)
                }
                for (index, row) in item.dto.exercises.enumerated() {
                    let planExercise = PlanExercise(
                        exercise: exercisesByName[NameKey.key(row.exercise)],
                        sortOrder: index,
                        targetSets: row.targetSets,
                        repRangeLow: row.repRangeLow,
                        repRangeHigh: row.repRangeHigh,
                        restSeconds: row.restSeconds,
                        notes: row.notes ?? "",
                        supersetGroup: row.supersetGroup
                    )
                    day.exercises.append(planExercise)
                }
            }

            if removing {
                for day in match.missingDays {
                    for workout in workouts where workout.planDay?.id == day.id {
                        workout.planDay = nil
                    }
                    context.delete(day)   // its plan exercises go with it (cascade)
                }
            }

            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        return message(for: summary, match: match, removedDays: removing ? match.missingDays.count : 0)
    }

    // MARK: Confirmation text

    private static func message(for summary: PlanImportPreview, match: PlanMatch, removedDays: Int) -> String {
        let addedExercises = match.libraryEntries.filter { $0.existing == nil }.count
        let updatedExercises = summary.libraryLines.count - addedExercises
        var parts: [String] = []
        if !summary.addedDays.isEmpty { parts.append(count(summary.addedDays.count, "day", "added")) }
        if !summary.changedDays.isEmpty { parts.append(count(summary.changedDays.count, "day", "changed")) }
        if removedDays > 0 { parts.append(count(removedDays, "day", "removed")) }
        if addedExercises > 0 { parts.append(count(addedExercises, "exercise", "added")) }
        if updatedExercises > 0 { parts.append(count(updatedExercises, "exercise", "updated")) }
        return parts.isEmpty ? "Plan is already up to date" : "Plan updated: " + parts.joined(separator: ", ")
    }

    private static func count(_ number: Int, _ noun: String, _ verb: String) -> String {
        "\(number) \(noun)\(number == 1 ? "" : "s") \(verb)"
    }
}
