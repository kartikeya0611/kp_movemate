import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

/// The exercises here are made up, so their parts come from the stored muscle names.
@MainActor
struct TrainedPartsTests {
    let ctx: ModelContext
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    init() throws {
        ctx = try makeContext()
    }

    private func exercise(_ muscle: String) -> Exercise {
        makeExercise("Made-up \(muscle)", muscles: [muscle], in: ctx)
    }

    private func planDay(_ exercises: [Exercise]) -> PlanDay {
        let day = PlanDay(name: "Day", sortOrder: 0, notes: nil)
        ctx.insert(day)
        for (order, exercise) in exercises.enumerated() {
            let item = PlanExercise(exercise: exercise, sortOrder: order, targetSets: 3,
                                    repRangeLow: 8, repRangeHigh: 12, restSeconds: 90, notes: "")
            ctx.insert(item)
            item.planDay = day
        }
        return day
    }

    @Test func wordsNameEachMuscleOnceInOneOrder() {
        #expect(Muscle.words(for: [.mainGlutes, .upperGlutes, .outerQuad, .sideShoulder, .upperChest])
            == "chest, side shoulder, quads, glutes")
        #expect(Muscle.words(for: []) == "")
    }

    @Test func onlyTickedWorkingSetsCount() {
        let worked = logWorkout(ctx, exercise: exercise("lats"), startedAt: start,
                                sets: [(1, nil, .normal, 40, 10), (2, nil, .drop, 30, 8)])
        let warmup = logWorkout(ctx, exercise: exercise("biceps"), startedAt: start,
                                sets: [(1, nil, .warmup, 10, 10)])
        let unticked = logWorkout(ctx, exercise: exercise("quads"), startedAt: start,
                                  sets: [(1, nil, .normal, 40, 10)])
        unticked.sets[0].completedAt = nil

        #expect(TrainedParts.parts(in: [worked, warmup, unticked], targets: .empty) == [.lats])
    }

    @Test func onlyFinishedWorkoutsCount() {
        let unfinished = logWorkout(ctx, exercise: exercise("lats"), startedAt: start,
                                    sets: [(1, nil, .normal, 40, 10)], finished: false)

        #expect(TrainedParts.parts(in: [unfinished], targets: .empty).isEmpty)
    }

    @Test func cardioAndDeletedExercisesCountForNothing() throws {
        let walk = makeExercise("Made-up Walk", muscles: ["cardio", "quads"], in: ctx)
        let gone = exercise("biceps")
        let workouts = [walk, gone].map {
            logWorkout(ctx, exercise: $0, startedAt: start, sets: [(1, nil, .normal, 40, 10)])
        }
        try ctx.save()
        ctx.delete(gone)

        #expect(TrainedParts.parts(in: workouts, targets: .empty).isEmpty)
        try ctx.save()
        #expect(TrainedParts.parts(in: workouts, targets: .empty).isEmpty)
    }

    @Test func dayTargetsAreTheUnionOfItsExercises() {
        let walk = makeExercise("Made-up Walk", muscles: ["cardio", "quads"], in: ctx)
        let day = planDay([exercise("lats"), exercise("biceps"), exercise("lats"), walk])

        #expect(TrainedParts.parts(of: day, targets: .empty) == [.lats, .bicepsLong, .bicepsShort])
    }

    @Test func emptyAndDeletedDaysTargetNothing() throws {
        let empty = planDay([])
        let gone = planDay([exercise("lats")])
        try ctx.save()
        ctx.delete(gone)

        #expect(TrainedParts.parts(of: empty, targets: .empty).isEmpty)
        #expect(TrainedParts.parts(of: gone, targets: .empty).isEmpty)
        try ctx.save()
        #expect(TrainedParts.parts(of: gone, targets: .empty).isEmpty)
    }
}
