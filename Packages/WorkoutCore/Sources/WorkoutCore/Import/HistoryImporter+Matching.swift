import Foundation
import SwiftData

extension HistoryImporter {
    /// A history file lined up against what is on the phone. Both the preview and the apply step
    /// start from this, so they always agree about what a file means. It reads the store and changes nothing.
    struct HistoryMatch {
        /// A workout from the file with the start time it will get.
        struct Entry {
            let dto: HistoryWorkoutDTO
            /// 12:00 on the workout's date.
            let start: Date
            /// The recorded source: the file's, or `museImport` when it isn't one the app knows.
            let source: WorkoutSource
        }

        /// Workouts to add, in file order.
        var willAdd: [Entry] = []
        /// Workouts already on the phone.
        var alreadyImported: [Entry] = []
        /// Workouts left out as repeats inside the file, worded for the preview.
        var skipped: [String] = []
        /// Names (trimmed) of exercises that will be created, in order of first appearance.
        var newExercises: [String] = []
        /// Notes about other workouts on the same day, worded for the preview.
        var sameDayNotes: [String] = []
        /// Exercises on the phone by `NameKey.key`; the first of a name wins.
        var exercisesByKey: [String: Exercise] = [:]
        /// Plan days on the phone by `NameKey.key`; the first of a name wins.
        var planDaysByKey: [String: PlanDay] = [:]
    }

    /// Lines `file` up against the store. Every date and exercise name is checked first, so a bad file
    /// is reported (as an `ImportError` with its line, using `source`) before anything is decided.
    /// Fetch problems are thrown as they come.
    static func match(
        _ file: HistoryFile,
        source: ImportSource,
        context: ModelContext,
        calendar: Calendar
    ) throws -> HistoryMatch {
        var match = HistoryMatch()

        var entries: [HistoryMatch.Entry] = []
        for (w, workout) in file.workouts.enumerated() {
            guard let start = startOfWorkout(on: workout.date, calendar: calendar) else {
                throw source.error(field: "workouts[\(w)].date", reason: "expected yyyy-MM-dd")
            }
            for (s, set) in workout.sets.enumerated() where NameKey.key(set.exercise).isEmpty {
                throw source.error(field: "workouts[\(w)].sets[\(s)].exercise", reason: "name is empty")
            }
            entries.append(.init(dto: workout, start: start, source: WorkoutSource(rawValue: workout.source) ?? .museImport))
        }

        for day in try context.fetch(FetchDescriptor<PlanDay>()) {
            let key = NameKey.key(day.name)
            if match.planDaysByKey[key] == nil { match.planDaysByKey[key] = day }
        }
        for exercise in try context.fetch(FetchDescriptor<Exercise>()) {
            let key = NameKey.key(exercise.name)
            if match.exercisesByKey[key] == nil { match.exercisesByKey[key] = exercise }
        }

        let stored = try context.fetch(FetchDescriptor<Workout>())
        let storedKeys = Set(stored.map { WorkoutKey(start: $0.startedAt, title: NameKey.looseTitle($0.title)) })
        var fileKeys = Set<WorkoutKey>()

        var newExerciseKeys = Set<String>()
        var notes: [String] = []
        for entry in entries {
            let title = NameKey.looseTitle(entry.dto.title)
            let key = WorkoutKey(start: entry.start, title: title)

            // The first copy of a session in the file counts; a later copy is only listed.
            guard fileKeys.insert(key).inserted else {
                match.skipped.append("\(NameKey.trimmed(entry.dto.title)) on \(entry.dto.date) appears twice in this file")
                continue
            }
            guard !storedKeys.contains(key) else {
                match.alreadyImported.append(entry)
                continue
            }
            match.willAdd.append(entry)

            for set in entry.dto.sets {
                let exerciseKey = NameKey.key(set.exercise)
                if match.exercisesByKey[exerciseKey] == nil, newExerciseKeys.insert(exerciseKey).inserted {
                    match.newExercises.append(NameKey.trimmed(set.exercise))
                }
            }

            // Anything else on that day is a second workout, whatever its title or time. (A real duplicate,
            // same noon start and same title, never gets here: it was listed as already imported above.)
            for other in stored where calendar.isDate(other.startedAt, inSameDayAs: entry.start) {
                let day = dayText(other.startedAt, calendar: calendar)
                // Only a workout recorded here was "logged in the app"; the rest came from an earlier import.
                let note = other.source == .app
                    ? "You also logged \(other.title) on \(day) in the app"
                    : "You already have \(other.title) on \(day)"
                if !notes.contains(note) { notes.append(note) }
            }
        }
        match.sameDayNotes = notes
        return match
    }

    /// The same day and title (compared loosely), the way a repeat is recognised.
    private struct WorkoutKey: Hashable {
        let start: Date
        let title: String
    }

    /// `2 Mar`, the same in every language and time zone setting.
    private static func dayText(_ date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "d MMM"
        return formatter.string(from: date)
    }
}
