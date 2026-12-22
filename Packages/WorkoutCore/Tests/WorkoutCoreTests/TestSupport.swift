import Foundation
import SwiftData
@testable import WorkoutCore

/// The real seed plan from the repo (`data/seed/plan.json`), read in place.
func seedPlanData() throws -> Data {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { url.deleteLastPathComponent() }
    return try Data(contentsOf: url.appending(path: "data/seed/plan.json"))
}

/// A fresh in-memory store with the full app schema.
@MainActor
func makeContext() throws -> ModelContext {
    ModelContext(try WorkoutStore.makeContainer(inMemory: true))
}

/// Logs one workout with one exercise slot and the given completed sets `(setIndex, side, type, kg, reps)`.
/// Every set is linked to both the workout and its exercise slot, like the app does.
@MainActor
@discardableResult
func logWorkout(
    _ ctx: ModelContext,
    exercise: Exercise,
    startedAt: Date,
    sets: [(Int, Side?, SetType, Double?, Int?)],
    finished: Bool = true
) -> Workout {
    let workout = Workout(
        planDay: nil,
        title: "Test",
        startedAt: startedAt,
        finishedAt: finished ? startedAt.addingTimeInterval(3600) : nil,
        source: .app
    )
    ctx.insert(workout)
    let item = WorkoutExercise(
        exercise: exercise, sortOrder: 0, targetSets: sets.count,
        repRangeLow: nil, repRangeHigh: nil, restSeconds: 90, notes: ""
    )
    ctx.insert(item)
    item.workout = workout
    for (order, spec) in sets.enumerated() {
        let set = WorkoutSet(
            exercise: exercise, setIndex: spec.0, setType: spec.2,
            weightKg: spec.3, reps: spec.4, side: spec.1, completedAt: startedAt
        )
        set.rowOrder = order
        ctx.insert(set)
        set.workout = workout
        set.workoutExercise = item
    }
    return workout
}
