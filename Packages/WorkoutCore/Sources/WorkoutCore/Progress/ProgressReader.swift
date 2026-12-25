import Foundation
import SwiftData

/// Reads what the Progress screens show out of the store, as plain values.
@MainActor
public enum ProgressReader {
    /// Nil when there is no such exercise (deleted) or it is cardio.
    public static func exercise(id: UUID, in context: ModelContext) throws -> ExerciseProgress? {
        var descriptor = FetchDescriptor<Exercise>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        guard let exercise = try context.fetch(descriptor).first, exercise.kind != .cardio else { return nil }

        // Only this exercise's ticked rows; the rest of the counting rule is checked in memory.
        let ticked = try context.fetch(FetchDescriptor<WorkoutSet>(
            predicate: #Predicate { $0.exercise?.id == id && $0.completedAt != nil }
        ))
        var workouts: [UUID: (id: UUID, date: Date, sets: [BestSet])] = [:]
        for set in ticked {
            guard set.setType != .warmup,
                  let workout = set.workout, workout.isFinished,
                  let counted = BestSet(weightKg: set.weightKg, reps: set.reps)
            else { continue }
            workouts[workout.id, default: (workout.id, workout.startedAt, [])].sets.append(counted)
        }
        return ExerciseProgress(exerciseID: id, name: exercise.name, workouts: Array(workouts.values))
    }
}
