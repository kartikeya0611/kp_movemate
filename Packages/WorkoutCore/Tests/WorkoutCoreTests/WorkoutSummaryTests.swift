import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct WorkoutSummaryTests {
    let ctx: ModelContext
    let lat: Exercise
    let single: Exercise
    let walk: Exercise
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    init() throws {
        ctx = try makeContext()
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        let all = try ctx.fetch(FetchDescriptor<Exercise>())
        lat = try #require(all.first { $0.name == "Lat Pulldown" })
        single = try #require(all.first { $0.name == "Single-Arm Cable Lat Pulldown" })
        walk = try #require(all.first { $0.kind == .cardio })
    }

    @Test func volumeIgnoresWarmupsAndUnticked() throws {
        let workout = logWorkout(ctx, exercise: lat, startedAt: t0, sets: [
            (0, nil, .warmup, 20, 10),
            (0, nil, .normal, 70, 10),
            (1, nil, .drop, 50, 10),
            (2, nil, .normal, nil, 10),
            (3, nil, .normal, 100, 10),
        ])
        workout.exercises[0].sortedSets[4].completedAt = nil
        #expect(WorkoutSummary.volumeKg(workout) == 70 * 10 + 50 * 10)
    }

    @Test func setCountsPairsAsOne() throws {
        let workout = logWorkout(ctx, exercise: single, startedAt: t0, sets: [
            (0, .left, .normal, 20, 10),
            (0, .right, .normal, 20, 10),
            (1, .left, .normal, 20, 10),
            (1, .right, .normal, 20, 10),
            (0, nil, .warmup, 10, 10),
        ])
        var counts = WorkoutSummary.setCounts(workout)
        #expect(counts.done == 3 && counts.total == 3)

        let rows = workout.exercises[0].sortedSets
        rows[3].completedAt = nil // second R unticked
        counts = WorkoutSummary.setCounts(workout)
        #expect(counts.done == 2 && counts.total == 3)
    }

    @Test func bestSetPicksHeaviestThenReps() throws {
        let workout = logWorkout(ctx, exercise: lat, startedAt: t0, sets: [
            (0, nil, .warmup, 100, 12),
            (0, nil, .normal, 70, 12),
            (1, nil, .normal, 72.5, 6),
            (2, nil, .normal, 72.5, 8),
            (3, nil, .normal, 80, 8),
        ])
        let item = workout.exercises[0]
        item.sortedSets[4].completedAt = nil
        #expect(WorkoutSummary.bestSetText(item) == "72.5 × 8")
        #expect(WorkoutSummary.bestSet(item)?.text == "72.5 kg × 8")

        item.sets.forEach { $0.completedAt = nil }
        #expect(WorkoutSummary.bestSetText(item) == nil)
    }

    @Test func bestSetBodyweightAndCardio() throws {
        let bodyweight = logWorkout(ctx, exercise: lat, startedAt: t0, sets: [
            (0, nil, .normal, nil, 12),
            (1, nil, .normal, nil, 15),
        ])
        #expect(WorkoutSummary.bestSetText(bodyweight.exercises[0]) == "BW × 15")

        let cardio = logWorkout(ctx, exercise: walk, startedAt: t0, sets: [(0, nil, .normal, nil, nil)])
        let row = cardio.exercises[0].sortedSets[0]
        row.durationMinutes = 15
        row.speedKmh = 5.5
        #expect(WorkoutSummary.bestSetText(cardio.exercises[0]) == "15 min · 5.5 km/h")
        row.durationMinutes = 20
        row.speedKmh = 6
        #expect(WorkoutSummary.bestSetText(cardio.exercises[0]) == "20 min · 6 km/h")
    }

    @Test func bestSetSkipsRowsWithoutReps() throws {
        let workout = logWorkout(ctx, exercise: lat, startedAt: t0, sets: [
            (0, nil, .normal, 100, 0),
            (1, nil, .normal, 80, nil),
            (2, nil, .normal, 50, 10),
        ])
        let item = workout.exercises[0]
        #expect(WorkoutSummary.bestSetText(item) == "50 × 10")

        item.sortedSets[2].completedAt = nil
        #expect(WorkoutSummary.bestSetText(item) == nil)
    }

    @Test func bestSetZeroKilogramsReadsBodyweight() throws {
        let workout = logWorkout(ctx, exercise: lat, startedAt: t0, sets: [(0, nil, .normal, 0, 12)])
        #expect(WorkoutSummary.bestSetText(workout.exercises[0]) == "BW × 12")
    }

    /// The icon of a workout without a known muscle: the weights', even after a walk.
    @Test func symbolSkipsAWalkBeforeTheWeights() throws {
        let workout = logWorkout(ctx, exercise: walk, startedAt: t0, sets: [(0, nil, .normal, nil, nil)])
        #expect(EquipmentSymbol.name(for: workout) == EquipmentSymbol.name(for: walk.equipment))

        try WorkoutSession.addExercise(lat, to: workout, completedAt: t0, in: ctx)
        #expect(EquipmentSymbol.name(for: workout) == EquipmentSymbol.name(for: lat.equipment))
        #expect(EquipmentSymbol.name(for: lat.equipment) != EquipmentSymbol.name(for: walk.equipment))
    }

    @Test func nextUpLabelSkipsTicked() throws {
        let workout = try WorkoutSession.start(day: pullDay(), at: t0, in: ctx)
        let first = workout.sortedExercises[0]
        // Everything unticked: the first row of the first exercise.
        #expect(WorkoutSummary.nextUpLabel(workout) == "Set 1 · Lat Pulldown")

        for row in first.sortedSets.prefix(2) { row.completedAt = t0 }
        #expect(WorkoutSummary.nextUpLabel(workout) == "Set 3 · Lat Pulldown")

        first.sortedSets.last?.completedAt = t0
        #expect(WorkoutSummary.nextUpLabel(workout) == "Set 1 L · Single-Arm Cable Lat Pulldown")

        let second = workout.sortedExercises[1]
        second.sortedSets[0].completedAt = t0
        #expect(WorkoutSummary.nextUpLabel(workout) == "Set 1 R · Single-Arm Cable Lat Pulldown")

        workout.sets.forEach { $0.completedAt = t0 }
        #expect(WorkoutSummary.nextUpLabel(workout) == nil)
    }

    @Test func nextUpLabelIncludesWarmups() throws {
        let workout = logWorkout(ctx, exercise: lat, startedAt: t0, sets: [
            (0, nil, .warmup, 20, 10),
            (0, nil, .normal, 70, 10),
        ])
        workout.sets.forEach { $0.completedAt = nil }
        #expect(WorkoutSummary.nextUpLabel(workout) == "Warm-up · Lat Pulldown")
    }

    @Test func formatWeight() {
        #expect(WorkoutSummary.formatWeight(70) == "70")
        #expect(WorkoutSummary.formatWeight(72.5) == "72.5")
        #expect(WorkoutSummary.formatWeight(0) == "0")
        #expect(WorkoutSummary.formatWeight(5.25) == "5.25")
    }

    @Test func isComplete() throws {
        let workout = logWorkout(ctx, exercise: lat, startedAt: t0, sets: [
            (0, nil, .normal, 70, 10),
            (1, nil, .normal, 70, 10),
        ])
        let item = workout.exercises[0]
        #expect(WorkoutSummary.isComplete(item))
        item.sortedSets[1].completedAt = nil
        #expect(!WorkoutSummary.isComplete(item))

        let empty = WorkoutExercise(exercise: lat, sortOrder: 1, targetSets: 0, repRangeLow: nil, repRangeHigh: nil, restSeconds: 0, notes: "")
        #expect(!WorkoutSummary.isComplete(empty))
    }

    @Test func tickedShareCountsRowsWarmupsIncluded() throws {
        let workout = logWorkout(ctx, exercise: single, startedAt: t0, sets: [
            (0, nil, .warmup, 10, 10),
            (0, .left, .normal, 20, 10),
            (0, .right, .normal, 20, 10),
            (1, nil, .normal, 20, 10),
        ])
        let item = workout.exercises[0]
        #expect(WorkoutSummary.tickedShare(item) == 1)

        item.sortedSets.suffix(2).forEach { $0.completedAt = nil }
        #expect(WorkoutSummary.tickedShare(item) == 0.5)

        item.sets.forEach { $0.completedAt = nil }
        #expect(WorkoutSummary.tickedShare(item) == 0)
    }

    @Test func tickedShareWithoutRowsIsZero() {
        let empty = WorkoutExercise(exercise: lat, sortOrder: 0, targetSets: 0, repRangeLow: nil, repRangeHigh: nil, restSeconds: 0, notes: "")
        ctx.insert(empty)
        #expect(WorkoutSummary.tickedShare(empty) == 0)
    }

    @Test func tickedShareSkipsDeletedRowsAndExercises() throws {
        let workout = logWorkout(ctx, exercise: lat, startedAt: t0, sets: [
            (0, nil, .normal, 70, 10),
            (1, nil, .normal, 70, 10),
        ])
        let item = workout.exercises[0]
        item.sortedSets[1].completedAt = nil
        try ctx.save()

        ctx.delete(item.sortedSets[1])
        #expect(WorkoutSummary.tickedShare(item) == 1, "before the save")
        try ctx.save()
        #expect(WorkoutSummary.tickedShare(item) == 1, "after the save")

        ctx.delete(item)
        #expect(WorkoutSummary.tickedShare(item) == 0)
    }

    private func pullDay() throws -> PlanDay {
        try #require(try ctx.fetch(FetchDescriptor<PlanDay>()).first { $0.name == "Pull" })
    }
}
