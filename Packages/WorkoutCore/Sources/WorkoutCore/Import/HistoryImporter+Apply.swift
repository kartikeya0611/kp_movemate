import Foundation
import SwiftData

extension HistoryImporter {
    /// Adds the workouts of a history file and returns a receipt of what was created, so the import can be undone.
    ///
    /// The file is lined up with `match`, the same step the preview uses, so what the user saw is what happens.
    /// A workout already on the phone, or a repeat inside the file, is left out. Everything is saved once, and if
    /// anything fails after the first change, `rollback()` puts the store back as it was.
    ///
    /// - A workout starts at 12:00 on its date and finishes `durationMin` later (or at its start without one).
    /// - Its plan day is found by name, else it has none; exercises are found by name, else created.
    /// - Sets are grouped into one exercise row per exercise, in order of first appearance.
    @discardableResult
    public static func apply(
        _ file: HistoryFile,
        source: ImportSource,
        context: ModelContext,
        calendar: Calendar = .current
    ) throws -> ImportReceipt {
        // Everything that can fail on the file's content happens before the first change.
        let match = try match(file, source: source, context: context, calendar: calendar)
        var exercises = match.exercisesByKey
        var workoutIDs: [UUID] = []
        var createdExerciseIDs: [UUID] = []

        do {
            for entry in match.willAdd {
                let dto = entry.dto
                let finish = dto.durationMin.map { entry.start.addingTimeInterval(Double($0) * 60) } ?? entry.start
                let workout = Workout(
                    planDay: dto.planDay.flatMap { match.planDaysByKey[NameKey.key($0)] },
                    title: NameKey.trimmed(dto.title),
                    startedAt: entry.start,
                    finishedAt: finish,
                    durationMinutes: dto.durationMin,
                    source: entry.source
                )
                context.insert(workout)
                workoutIDs.append(workout.id)

                // One WorkoutExercise per exercise, in order of first appearance.
                var slots: [String: WorkoutExercise] = [:]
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
                            createdExerciseIDs.append(created.id)
                            return created
                        }()
                        slot = WorkoutExercise(
                            exercise: exercise,
                            sortOrder: slots.count,
                            targetSets: 0,
                            repRangeLow: nil,
                            repRangeHigh: nil,
                            restSeconds: exercise.defaultRestSeconds,
                            notes: ""
                        )
                        slots[key] = slot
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
                        completedAt: entry.start
                    )
                    set.rowOrder = slot.sets.count
                    slot.targetSets += 1
                    workout.sets.append(set)
                    slot.sets.append(set)
                }
            }

            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        return ImportReceipt(
            workoutIDs: workoutIDs,
            createdExerciseIDs: createdExerciseIDs,
            summary: summary(workouts: workoutIDs.count, newExercises: createdExerciseIDs.count))
    }

    /// `"3 workouts added, 1 new exercise"`, or `"No new workouts"` when nothing was added.
    private static func summary(workouts: Int, newExercises: Int) -> String {
        guard workouts > 0 else { return "No new workouts" }
        var text = "\(workouts) workout\(workouts == 1 ? "" : "s") added"
        if newExercises > 0 { text += ", \(newExercises) new exercise\(newExercises == 1 ? "" : "s")" }
        return text
    }
}
