import Foundation
import SwiftData

extension PlanImporter {
    /// Describes what importing `file` would change, without changing or saving anything.
    ///
    /// Throws an `ImportError` (with its line in the pasted text, using `source`) when a day uses an exercise
    /// that is neither in the file's exercises list nor already in the library.
    public static func preview(_ file: PlanFile, source: ImportSource, context: ModelContext) throws -> PlanImportPreview {
        try preview(of: try match(file, source: source, context: context), context: context)
    }

    /// The preview for a match that has already been made, so apply can describe exactly what it is about to do.
    static func preview(of match: PlanMatch, context: ModelContext) throws -> PlanImportPreview {
        var preview = PlanImportPreview(
            addedDays: [], changedDays: [], unchangedDays: [], missingDays: [],
            libraryLines: [], skipped: match.skipped, renameHint: nil, dayOrder: nil)

        for day in match.days {
            let name = NameKey.trimmed(day.dto.name)
            guard let existing = day.existing else {
                let lines = day.dto.exercises.map { "+ " + addedText($0, in: match) }
                preview.addedDays.append(.init(name: name, lines: lines))
                continue
            }
            let lines = changeLines(from: existing, to: day.dto, in: match)
            if lines.isEmpty {
                preview.unchangedDays.append(existing.name)
            } else {
                preview.changedDays.append(.init(name: existing.name, lines: lines))
            }
        }

        let workouts = try context.fetch(FetchDescriptor<Workout>())
        preview.missingDays = match.missingDays.map { day in
            // `Workout.planDay` has no inverse, so the links are counted from the workouts' side.
            .init(name: day.name, linkedWorkouts: workouts.filter { $0.planDay?.id == day.id }.count)
        }

        for entry in match.libraryEntries {
            if let existing = entry.existing {
                let changes = libraryChanges(from: existing, to: entry.dto)
                if !changes.isEmpty {
                    preview.libraryLines.append("\(existing.name): \(changes.joined(separator: ", "))")
                }
            } else {
                preview.libraryLines.append("New: \(NameKey.trimmed(entry.dto.name))")
            }
        }

        if preview.addedDays.count == 1, preview.missingDays.count == 1,
           let added = preview.addedDays.first, let missing = preview.missingDays.first {
            preview.renameHint = "Looks like a rename? Turn on 'Also remove' to replace \(missing.name) with \(added.name)"
        }

        preview.dayOrder = newDayOrder(match)
        return preview
    }

    // MARK: Days

    /// The day names in their order after the import, or nil when the days already on the phone keep their order.
    /// Missing days stay in the list (they are only removed when the user asks), and so do days that don't
    /// change. New days tacked on at the end are not a change of order.
    private static func newDayOrder(_ match: PlanMatch) -> [String]? {
        var entries: [(order: Int, name: String)] = []
        var current: [(order: Int, name: String)] = []
        for day in match.days {
            let name = day.existing?.name ?? NameKey.trimmed(day.dto.name)
            entries.append((day.dto.sortOrder, name))
            if let existing = day.existing { current.append((existing.sortOrder, existing.name)) }
        }
        for day in match.missingDays {
            entries.append((day.sortOrder, day.name))
            current.append((day.sortOrder, day.name))
        }
        let after = entries.sorted { orderedBefore($0.order, $0.name, $1.order, $1.name) }.map(\.name)
        let before = current.sorted { orderedBefore($0.order, $0.name, $1.order, $1.name) }.map(\.name)
        return Array(after.prefix(before.count)) == before ? nil : after
    }

    /// The lines that describe how `existing` becomes `dto`. Empty when they are the same.
    /// Added and changed exercises come in file order, then removed ones, then an order change, then day-level changes.
    private static func changeLines(from existing: PlanDay, to dto: PlanDayDTO, in match: PlanMatch) -> [String] {
        var lines: [String] = []
        var unmatched = existing.sortedExercises
        var keptOrder: [Int] = []   // positions in the old list, in the order the file has them

        for item in dto.exercises {
            let key = NameKey.key(item.exercise)
            if let position = unmatched.firstIndex(where: { NameKey.key($0.exercise?.name ?? "") == key }) {
                let old = unmatched.remove(at: position)
                keptOrder.append(old.sortOrder)
                if let line = changeText(from: old, to: item) { lines.append(line) }
            } else {
                lines.append("+ " + addedText(item, in: match))
            }
        }
        for old in unmatched {
            lines.append("− " + (old.exercise?.name ?? "Unknown exercise"))
        }
        if keptOrder != keptOrder.sorted() { lines.append("Order changed") }

        if (existing.notes ?? "") != (dto.notes ?? "") { lines.append("Day notes changed") }
        if existing.sortOrder != dto.sortOrder { lines.append("Day position changed") }
        return lines
    }

    // MARK: Exercises in a day

    /// `Cable Fly 3×10–12`, or `Treadmill Walk 1 set` when there are no reps.
    private static func addedText(_ item: PlanExerciseDTO, in match: PlanMatch) -> String {
        let name = displayName(item.exercise, in: match)
        if let reps = repsText(low: item.repRangeLow, high: item.repRangeHigh) {
            return "\(name) \(item.targetSets)×\(reps)"
        }
        return "\(name) \(item.targetSets) \(item.targetSets == 1 ? "set" : "sets")"
    }

    /// The exercise name as the file spells it in its library list, else as the day does.
    private static func displayName(_ name: String, in match: PlanMatch) -> String {
        let key = NameKey.key(name)
        let entry = match.libraryEntries.first { NameKey.key($0.dto.name) == key }
        return entry?.existing?.name ?? NameKey.trimmed(entry?.dto.name ?? name)
    }

    /// `Lat Pulldown: 3→4 sets, rest 150→120 s`, or nil when nothing about the exercise changes.
    private static func changeText(from old: PlanExercise, to item: PlanExerciseDTO) -> String? {
        var parts: [String] = []
        if old.targetSets != item.targetSets { parts.append("\(old.targetSets)→\(item.targetSets) sets") }
        let oldReps = repsText(low: old.repRangeLow, high: old.repRangeHigh)
        let newReps = repsText(low: item.repRangeLow, high: item.repRangeHigh)
        if oldReps != newReps { parts.append("reps \(oldReps ?? "none")→\(newReps ?? "none")") }
        if old.restSeconds != item.restSeconds { parts.append("rest \(old.restSeconds)→\(item.restSeconds) s") }
        if old.notes != (item.notes ?? "") { parts.append("notes changed") }
        if old.supersetGroup != item.supersetGroup { parts.append("superset changed") }
        guard !parts.isEmpty else { return nil }
        return "\(old.exercise?.name ?? "Unknown exercise"): \(parts.joined(separator: ", "))"
    }

    /// `10–12`, or `10` when both ends are the same; nil when there is no rep target (cardio).
    private static func repsText(low: Int?, high: Int?) -> String? {
        switch (low, high) {
        case let (low?, high?): low == high ? "\(low)" : "\(low)–\(high)"
        case let (value?, nil), let (nil, value?): "\(value)"
        case (nil, nil): nil
        }
    }

    // MARK: Library

    /// What would change about a library exercise, like `rest 150→120 s`. Empty when nothing does.
    private static func libraryChanges(from old: Exercise, to dto: ExerciseDTO) -> [String] {
        var changes: [String] = []
        let oldMuscles = old.primaryMuscles.map(NameKey.trimmed)
        let newMuscles = dto.primaryMuscles.map(NameKey.trimmed)
        if oldMuscles != newMuscles {
            changes.append("muscles \(oldMuscles.joined(separator: ", "))→\(newMuscles.joined(separator: ", "))")
        }
        if old.equipment != dto.equipment { changes.append("equipment \(old.equipment)→\(dto.equipment)") }
        if old.formCues != dto.formCues { changes.append("form cues changed") }
        if old.isUnilateral != dto.isUnilateral {
            changes.append(dto.isUnilateral ? "now one side at a time" : "now both sides together")
        }
        if old.defaultRestSeconds != dto.defaultRestSeconds {
            changes.append("rest \(old.defaultRestSeconds)→\(dto.defaultRestSeconds) s")
        }
        return changes
    }
}
