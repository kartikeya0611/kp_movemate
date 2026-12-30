import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct FinishSummaryTests {
    let ctx: ModelContext
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    init() throws {
        ctx = try makeContext()
    }

    private func exercise(_ muscle: String) -> Exercise {
        makeExercise("Made-up \(muscle)", muscles: [muscle], in: ctx)
    }

    private func summary(_ workout: Workout, records: [ProgressOverview.NewRecord] = []) -> FinishSummary {
        FinishSummary(workout: workout, records: records, targets: .empty)
    }

    @Test func itHoldsTheWorkoutsPlainValues() {
        let workout = emptyWorkout(ctx, at: start)
        addSlot(ctx, exercise("lats"), to: workout, sets: [(0, nil, .warmup), (0, nil, .normal)])
        addSlot(ctx, exercise("biceps"), to: workout, sets: [(0, .right, .normal), (0, .left, .normal)])
        let record = ProgressOverview.NewRecord(id: UUID(), name: "Made-up", result: "50 kg × 10", gain: "+1 rep")

        let result = summary(workout, records: [record])

        #expect(result.id == workout.id)
        #expect(result.title == "Made-up day")
        #expect(result.minutes == 60)
        // The warm-up counts and the pair is one set, as on the workout screen.
        #expect(result.setCount == 3)
        #expect(result.records == [record])
    }

    @Test func theSetCountIsTheWorkoutsOwn() {
        let workout = emptyWorkout(ctx, at: start)
        addSlot(ctx, exercise("lats"), to: workout, sets: [(0, nil, .warmup), (0, .left, .normal)])

        let result = summary(workout)

        // A left row alone is not a set there, though its muscle was trained.
        #expect(result.setCount == WorkoutSummary.setCounts(workout).done)
        #expect(result.setCount == 1)
        #expect(result.muscles == [.lats])
    }

    @Test func musclesComeInTheOrderOfTheirFirstTick() {
        let workout = emptyWorkout(ctx, at: start)
        let lats = exercise("lats")
        // The first slot was ticked last.
        addSlot(ctx, exercise("calves"), to: workout, sets: normalSets(1), tickedAt: start.addingTimeInterval(300))
        addSlot(ctx, lats, to: workout, sets: normalSets(1), tickedAt: start.addingTimeInterval(100))
        addSlot(ctx, exercise("upper chest"), to: workout, sets: normalSets(1),
                tickedAt: start.addingTimeInterval(200))
        addSlot(ctx, lats, to: workout, sets: normalSets(1), tickedAt: start.addingTimeInterval(400))

        let result = summary(workout)

        #expect(result.muscles == [.lats, .chest, .calves])
        #expect(result.parts == [.lats: [.lats], .chest: [.upperChest], .calves: [.upperCalf, .lowerCalf]])
        #expect(result.setCount == 4)
    }

    @Test func unknownAndDeletedExercisesLightNothing() throws {
        let workout = emptyWorkout(ctx, at: start)
        addSlot(ctx, exercise("something else"), to: workout, sets: normalSets(2))
        let gone = exercise("lats")
        addSlot(ctx, gone, to: workout, sets: normalSets(1))
        try ctx.save()
        ctx.delete(gone)

        let result = summary(workout)

        #expect(result.muscles.isEmpty)
        #expect(result.parts.isEmpty)
        #expect(result.setCount == 3)
    }

    @Test func cardioOnlyHasNoMuscles() {
        let workout = emptyWorkout(ctx, at: start)
        addSlot(ctx, exercise("cardio"), to: workout, sets: normalSets(1))

        let result = summary(workout)

        #expect(result.muscles.isEmpty)
        #expect(result.setCount == 1)
        #expect(result.isCardioOnly)

        addSlot(ctx, exercise("something else"), to: workout, sets: normalSets(1))
        #expect(!summary(workout).isCardioOnly)
    }

    /// Every muscle must be seen on the side it is best shown on.
    @Test(arguments: [
        ([], []),
        (["chest", "front shoulder", "side shoulder"], [.front]),
        (["lats", "upper back"], [.back]),
        (["chest", "triceps"], [.front, .back]),
        (["lats", "forearms"], [.front, .back]),
        (["calves"], [.back]),
    ] as [([String], [BodySide])])
    func itShowsTheSidesWithTrainedMuscles(muscles: [String], sides: [BodySide]) {
        let workout = emptyWorkout(ctx, at: start)
        for muscle in muscles {
            addSlot(ctx, exercise(muscle), to: workout, sets: normalSets(1))
        }

        #expect(summary(workout).sides == sides)
    }

    /// Finishing deletes the unticked rows a moment before the finish screen reads the workout.
    @Test func aWalkWithAnUntickedStrengthExerciseIsCardioOnly() throws {
        let workout = emptyWorkout(ctx, at: start)
        workout.finishedAt = nil
        let walk = makeExercise("Made-up walk", muscles: ["cardio"], in: ctx)
        addSlot(ctx, walk, to: workout, sets: normalSets(1))
        addSlot(ctx, exercise("lats"), to: workout, sets: normalSets(3))
        for set in workout.sets where set.exercise !== walk { set.completedAt = nil }
        try ctx.save()
        #expect(!WorkoutSummary.isCardioOnly(workout))

        try WorkoutSession.finish(workout, at: start.addingTimeInterval(1200), in: ctx)
        let result = summary(workout, records: try ProgressReader.records(of: workout, in: ctx))

        #expect(result.isCardioOnly)
        #expect(WorkoutSummary.isCardioOnly(workout))
        #expect(result.setCount == 1)
        #expect(result.muscles.isEmpty)
        #expect(result.records.isEmpty)
    }
}
