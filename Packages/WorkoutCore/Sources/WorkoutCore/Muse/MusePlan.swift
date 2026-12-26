import Foundation

/// A plan Muse sent through the inbox, read and checked. The inbox (`cleanPlan` in `inbox/worker.js`) has
/// already checked it, but what arrives is untrusted, so everything is checked again here.
/// The two must accept and refuse the same plans. Pasted files are read by `ImportFile.read(text:)` and aren't held to these limits.
public struct MusePlan: Sendable {
    public let file: PlanFile
    /// Days Muse suggests removing, trimmed.
    public let removeDays: [String]

    /// Limits for plans from Muse, the same as in `inbox/worker.js`.
    private enum Limit {
        static let bytes = 200_000
        static let days = 14
        static let exercisesPerDay = 1...30
        static let nameLength = 1...100
        static let textLength = 1000
        static let sets = 1...20
        static let reps = 1...200
        static let restSeconds = 0...1800
        /// The whole numbers JavaScript can hold exactly.
        static let wholeNumber = -9_007_199_254_740_991...9_007_199_254_740_991
    }

    /// The one field a plan from Muse has on top of a plan file.
    private struct Extras: Decodable {
        var removeDays: [String]?
    }

    /// Reads and checks a plan. Every problem comes back as an `ImportError` that names the field.
    /// The inbox sends the JSON alone, so it is read as it is: looking for code fences, as in pasted text,
    /// could mistake a note for one.
    public static func read(_ json: String) throws(ImportError) -> (plan: MusePlan, source: ImportSource) {
        // Checked first, so an oversized plan isn't parsed.
        guard json.utf8.count <= Limit.bytes else {
            throw ImportError(field: "plan", line: nil, reason: "The plan is larger than \(Limit.bytes / 1000) KB.")
        }
        let source = ImportSource(json: json, lineOffset: 0)
        guard case let .plan(file) = try ImportFile.read(source) else {
            throw ImportError(field: nil, line: nil, reason: "This is a workout history, not a plan.")
        }
        let plan = MusePlan(file: file, removeDays: try removeDays(in: source))
        try plan.check(source)
        return (plan, source)
    }

    private static func removeDays(in source: ImportSource) throws(ImportError) -> [String] {
        do {
            let extras = try JSONDecoder().decode(Extras.self, from: Data(source.json.utf8))
            return (extras.removeDays ?? []).map(NameKey.trimmed)
        } catch let error as DecodingError {
            guard case let .invalidFile(field, reason) = PlanImportError(error) else {
                throw source.error(field: "removeDays", reason: "The list can't be read.")
            }
            throw source.error(field: field, reason: reason)
        } catch {
            throw source.error(field: "removeDays", reason: "The list can't be read.")
        }
    }

    // MARK: Limits

    private func check(_ source: ImportSource) throws(ImportError) {
        for (index, exercise) in file.exercises.enumerated() {
            let at = "exercises[\(index)]"
            try Self.checkName(exercise.name, "\(at).name", source)
            try Self.check(exercise.defaultRestSeconds, in: Limit.restSeconds, "Rest seconds", "\(at).defaultRestSeconds", source)
            for (cueIndex, cue) in exercise.formCues.enumerated() {
                try Self.checkText(cue, "A form cue", "\(at).formCues[\(cueIndex)]", source)
            }
        }

        guard file.planDays.count <= Limit.days else {
            throw source.error(field: "planDays", reason: "A plan can have at most \(Limit.days) days.")
        }
        guard !file.planDays.isEmpty || !removeDays.isEmpty else {
            throw source.error(field: "planDays", reason: "The plan has no days.")
        }
        var dayKeys: Set<String> = []
        for (index, day) in file.planDays.enumerated() {
            try Self.check(day, at: "planDays[\(index)]", source)
            guard dayKeys.insert(NameKey.key(day.name)).inserted else {
                throw source.error(field: "planDays[\(index)].name", reason: "This day is in the plan twice.")
            }
        }
        for (index, name) in removeDays.enumerated() {
            try Self.checkName(name, "removeDays[\(index)]", source)
            guard !dayKeys.contains(NameKey.key(name)) else {
                throw source.error(
                    field: "removeDays[\(index)]", reason: "The plan both changes this day and removes it.")
            }
        }
    }

    private static func check(_ day: PlanDayDTO, at: String, _ source: ImportSource) throws(ImportError) {
        try checkName(day.name, "\(at).name", source)
        try check(day.sortOrder, in: Limit.wholeNumber, "The day's position", "\(at).sortOrder", source)
        try checkText(day.notes, "A day's notes", "\(at).notes", source)
        guard Limit.exercisesPerDay.contains(day.exercises.count) else {
            throw source.error(
                field: "\(at).exercises",
                reason: "A day needs \(Limit.exercisesPerDay.lowerBound) to \(Limit.exercisesPerDay.upperBound) exercises.")
        }
        for (index, row) in day.exercises.enumerated() {
            try check(row, at: "\(at).exercises[\(index)]", source)
        }
    }

    /// Checks one exercise inside a day.
    private static func check(_ row: PlanExerciseDTO, at: String, _ source: ImportSource) throws(ImportError) {
        try checkName(row.exercise, "\(at).exercise", source)
        try check(row.targetSets, in: Limit.sets, "Sets", "\(at).targetSets", source)
        try check(row.repRangeLow, in: Limit.reps, "Reps", "\(at).repRangeLow", source)
        try check(row.repRangeHigh, in: Limit.reps, "Reps", "\(at).repRangeHigh", source)
        if let low = row.repRangeLow, let high = row.repRangeHigh, low > high {
            throw source.error(field: "\(at).repRangeHigh", reason: "The highest reps are below the lowest.")
        }
        try check(row.restSeconds, in: Limit.restSeconds, "Rest seconds", "\(at).restSeconds", source)
        try checkText(row.notes, "An exercise's notes", "\(at).notes", source)
        try check(row.supersetGroup, in: Limit.wholeNumber, "The superset group", "\(at).supersetGroup", source)
    }

    private static func check(
        _ value: Int?, in range: ClosedRange<Int>, _ what: String, _ field: String, _ source: ImportSource
    ) throws(ImportError) {
        guard let value, !range.contains(value) else { return }
        throw source.error(field: field, reason: "\(what) must be from \(range.lowerBound) to \(range.upperBound).")
    }

    private static func checkName(_ name: String, _ field: String, _ source: ImportSource) throws(ImportError) {
        guard Limit.nameLength.contains(NameKey.trimmed(name).count) else {
            throw source.error(
                field: field,
                reason: "A name needs \(Limit.nameLength.lowerBound) to \(Limit.nameLength.upperBound) characters.")
        }
    }

    private static func checkText(
        _ text: String?, _ what: String, _ field: String, _ source: ImportSource
    ) throws(ImportError) {
        guard let text, text.count > Limit.textLength else { return }
        throw source.error(field: field, reason: "\(what) can have at most \(Limit.textLength) characters.")
    }
}
