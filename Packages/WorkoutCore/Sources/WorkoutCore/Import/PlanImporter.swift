import Foundation
import SwiftData

/// Loads a plan file into SwiftData.
@MainActor
public enum PlanImporter {
    /// Seeds the plan on first launch. Does nothing (returns `false`) if any plan day already exists,
    /// so the user's edits and later Muse updates are never overwritten.
    /// Validates the whole file before inserting anything.
    @discardableResult
    public static func seedIfEmpty(context: ModelContext, planData: Data) throws -> Bool {
        let file = try PlanFile.decode(from: planData)
        guard try context.fetchCount(FetchDescriptor<PlanDay>()) == 0 else { return false }

        // Exercises matched by name, case-insensitive; the first entry of a name wins.
        var exercisesByName: [String: ExerciseDTO] = [:]
        var exerciseOrder: [String] = []
        for dto in file.exercises {
            let key = dto.name.lowercased()
            guard exercisesByName[key] == nil else { continue }
            exercisesByName[key] = dto
            exerciseOrder.append(key)
        }

        for day in file.planDays {
            for item in day.exercises where exercisesByName[item.exercise.lowercased()] == nil {
                throw PlanImportError.unknownExercise(name: item.exercise, day: day.name)
            }
        }

        var models: [String: Exercise] = [:]
        for key in exerciseOrder {
            guard let dto = exercisesByName[key] else { continue }
            let exercise = Exercise(
                name: dto.name,
                primaryMuscles: dto.primaryMuscles,
                equipment: dto.equipment,
                formCues: dto.formCues,
                isUnilateral: dto.isUnilateral,
                defaultRestSeconds: dto.defaultRestSeconds
            )
            context.insert(exercise)
            models[key] = exercise
        }

        for dayDTO in file.planDays {
            let day = PlanDay(name: dayDTO.name, sortOrder: dayDTO.sortOrder, notes: dayDTO.notes)
            context.insert(day)
            for (index, item) in dayDTO.exercises.enumerated() {
                let planExercise = PlanExercise(
                    exercise: models[item.exercise.lowercased()],
                    sortOrder: index,
                    targetSets: item.targetSets,
                    repRangeLow: item.repRangeLow,
                    repRangeHigh: item.repRangeHigh,
                    restSeconds: item.restSeconds,
                    notes: item.notes ?? "",
                    supersetGroup: item.supersetGroup
                )
                day.exercises.append(planExercise)
            }
        }

        try context.save()
        return true
    }
}
