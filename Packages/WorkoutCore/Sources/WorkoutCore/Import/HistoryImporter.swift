import Foundation
import SwiftData

/// Loads a history file into SwiftData as finished workouts.
@MainActor
public enum HistoryImporter {
    /// Imports every workout in the file and returns how many were added.
    /// A workout already in the store (same start time and title) is skipped, so importing twice adds nothing.
    /// Validates the whole file before inserting anything, and saves once.
    @discardableResult
    public static func importHistory(
        context: ModelContext,
        data: Data,
        calendar: Calendar = .current
    ) throws -> Int {
        let file = try HistoryFile.decode(from: data)

        // Validate everything first, so a bad file inserts nothing.
        var startTimes: [Date] = []
        for (w, workout) in file.workouts.enumerated() {
            guard let start = startOfWorkout(on: workout.date, calendar: calendar) else {
                throw PlanImportError.invalidFile(field: "workouts[\(w)].date", reason: "expected yyyy-MM-dd")
            }
            startTimes.append(start)
            for (s, set) in workout.sets.enumerated() where NameKey.key(set.exercise).isEmpty {
                throw PlanImportError.invalidFile(field: "workouts[\(w)].sets[\(s)].exercise", reason: "name is empty")
            }
        }

        var planDays: [String: PlanDay] = [:]
        for day in try context.fetch(FetchDescriptor<PlanDay>()) {
            let key = NameKey.key(day.name)
            if planDays[key] == nil { planDays[key] = day }
        }
        var exercises: [String: Exercise] = [:]
        for existing in try context.fetch(FetchDescriptor<Exercise>()) {
            let key = NameKey.key(existing.name)
            if exercises[key] == nil { exercises[key] = existing }
        }
        var seen = Set<WorkoutKey>()
        for existing in try context.fetch(FetchDescriptor<Workout>()) {
            seen.insert(WorkoutKey(startedAt: existing.startedAt, title: existing.title))
        }

        var added = 0
        for (dto, start) in zip(file.workouts, startTimes) {
            guard seen.insert(WorkoutKey(startedAt: start, title: dto.title)).inserted else { continue }

            let finish = dto.durationMin.map { start.addingTimeInterval(Double($0) * 60) } ?? start
            let workout = Workout(
                planDay: dto.planDay.flatMap { planDays[NameKey.key($0)] },
                title: dto.title,
                startedAt: start,
                finishedAt: finish,
                durationMinutes: dto.durationMin,
                source: WorkoutSource(rawValue: dto.source) ?? .museImport
            )
            context.insert(workout)

            // One WorkoutExercise per exercise, in order of first appearance.
            var slots: [String: WorkoutExercise] = [:]
            var slotOrder: [WorkoutExercise] = []
            for setDTO in dto.sets {
                let key = NameKey.key(setDTO.exercise)
                let slot: WorkoutExercise
                if let existing = slots[key] {
                    slot = existing
                } else {
                    let exercise = exercises[key] ?? {
                        let created = Exercise(
                            name: NameKey.trimmed(setDTO.exercise),
                            primaryMuscles: [],
                            equipment: "other",
                            formCues: [],
                            isUnilateral: false,
                            defaultRestSeconds: 90
                        )
                        context.insert(created)
                        exercises[key] = created
                        return created
                    }()
                    slot = WorkoutExercise(
                        exercise: exercise,
                        sortOrder: slotOrder.count,
                        targetSets: 0,
                        repRangeLow: nil,
                        repRangeHigh: nil,
                        restSeconds: exercise.defaultRestSeconds,
                        notes: ""
                    )
                    slots[key] = slot
                    slotOrder.append(slot)
                    workout.exercises.append(slot)
                }

                let set = WorkoutSet(
                    exercise: slot.exercise,
                    setIndex: setDTO.setIndex,
                    weightKg: setDTO.weightKg,
                    reps: setDTO.reps,
                    side: setDTO.side,
                    durationMinutes: setDTO.durationMin,
                    speedKmh: setDTO.speedKmh,
                    inclinePercent: setDTO.inclineLevel,
                    completedAt: start
                )
                set.rowOrder = slot.sets.count
                slot.targetSets += 1
                workout.sets.append(set)
                slot.sets.append(set)
            }
            added += 1
        }

        try context.save()
        return added
    }

    private struct WorkoutKey: Hashable {
        let startedAt: Date
        let title: String
    }

    /// 12:00 on the given `yyyy-MM-dd` day in `calendar`, or nil if the text isn't a real date.
    private static func startOfWorkout(on text: String, calendar: Calendar) -> Date? {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
        else { return nil }
        let components = DateComponents(year: year, month: month, day: day, hour: 12)
        guard let date = calendar.date(from: components) else { return nil }
        // calendar.date(from:) rolls invalid days over (Feb 30 -> Mar 2), so check it round-trips.
        let back = calendar.dateComponents([.year, .month, .day], from: date)
        guard back.year == year, back.month == month, back.day == day else { return nil }
        return date
    }
}
