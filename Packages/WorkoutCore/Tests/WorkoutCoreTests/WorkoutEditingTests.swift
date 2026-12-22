import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct WorkoutEditingTests {
    let ctx: ModelContext
    let pull: PlanDay
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)
    let earlier = Date(timeIntervalSince1970: 1_699_000_000)

    init() throws {
        ctx = try makeContext()
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        pull = try #require(try ctx.fetch(FetchDescriptor<PlanDay>()).first { $0.name == "Pull" })
    }

    // MARK: - Helpers

    private func exercise(_ name: String) throws -> Exercise {
        try #require(try ctx.fetch(FetchDescriptor<Exercise>()).first { $0.name == name })
    }

    private func item(_ name: String, in workout: Workout) throws -> WorkoutExercise {
        try #require(workout.exercises.first { $0.exercise?.name == name })
    }

    private func labels(_ item: WorkoutExercise) -> [String] {
        item.sortedSets.map(WorkoutSession.setLabel)
    }

    // MARK: - Add exercise

    @Test func addExerciseDefaults() throws {
        let pullUp = try exercise("Pull-Up")
        logWorkout(ctx, exercise: pullUp, startedAt: earlier, sets: [(0, nil, .normal, 10, 8), (1, nil, .normal, 5, 7)])
        let workout = try WorkoutSession.startEmpty(at: t0, in: ctx)

        let first = try WorkoutSession.addExercise(pullUp, to: workout, in: ctx)
        let second = try WorkoutSession.addExercise(try exercise("Lat Pulldown"), to: workout, in: ctx)

        #expect(first.workout === workout)
        #expect(first.sortOrder == 0)
        #expect(second.sortOrder == 1)
        #expect(first.targetSets == 3)
        #expect(first.restSeconds == 180)
        #expect(first.repRangeLow == nil && first.repRangeHigh == nil)
        let rows = first.sortedSets
        #expect(rows.map(\.setIndex) == [0, 1, 2])
        #expect(rows.map(\.rowOrder) == [0, 1, 2])
        #expect(rows.allSatisfy { !$0.isCompleted && $0.workout === workout && $0.setType == .normal })
        #expect(rows.map(\.weightKg) == [10, 5, 5])
        #expect(rows.map(\.reps) == [8, 7, 7])
        #expect(workout.sortedExercises.map { $0.exercise?.name } == ["Pull-Up", "Lat Pulldown"])
    }

    @Test func addCardioExerciseOneRow() throws {
        let workout = try WorkoutSession.startEmpty(at: t0, in: ctx)
        let walk = try WorkoutSession.addExercise(try exercise("Treadmill Incline Walk"), to: workout, in: ctx)

        #expect(walk.targetSets == 1)
        #expect(walk.restSeconds == 0)
        #expect(walk.sets.count == 1)
        #expect(walk.sortedSets.first?.side == nil)
    }

    @Test func addExerciseAndReplaceInEditModeAreTicked() throws {
        let workout = try WorkoutSession.startEmpty(at: t0, in: ctx)
        let added = try WorkoutSession.addExercise(try exercise("Pull-Up"), to: workout, completedAt: t0, in: ctx)
        #expect(added.sets.allSatisfy { $0.completedAt == t0 })

        try WorkoutSession.replaceExercise(added, with: try exercise("Cable Wood Chop"), completedAt: t0, in: ctx)
        #expect(added.sets.count == 6)
        #expect(added.sets.allSatisfy { $0.completedAt == t0 })
    }

    // MARK: - Add set

    @Test func addSetCopiesRowAbove() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let lat = try item("Lat Pulldown", in: workout)
        let last = try #require(lat.sortedSets.last)
        last.weightKg = 70
        last.reps = 8

        try WorkoutSession.addSet(to: lat, in: ctx)

        let rows = lat.sortedSets
        #expect(rows.count == 4)
        let added = try #require(rows.last)
        #expect(added.setIndex == 3)
        #expect(added.rowOrder == 3)
        #expect(added.weightKg == 70 && added.reps == 8)
        #expect(added.setType == .normal)
        #expect(!added.isCompleted)
        #expect(added.workout === workout)

        // Unilateral: a new L+R pair, each side copied from its own side.
        let single = try item("Single-Arm Cable Lat Pulldown", in: workout)
        let before = single.sortedSets
        before[2].weightKg = 20
        before[2].reps = 10
        before[3].weightKg = 22
        before[3].reps = 9

        try WorkoutSession.addSet(to: single, in: ctx)

        let pair = Array(single.sortedSets.suffix(2))
        #expect(single.sets.count == 6)
        #expect(pair.map(\.side) == [.left, .right])
        #expect(pair.map(\.setIndex) == [2, 2])
        #expect(pair.map(\.rowOrder) == [4, 5])
        #expect(pair.map(\.weightKg) == [20, 22])
        #expect(pair.map(\.reps) == [10, 9])
    }

    @Test func addSetWithNoWorkingRowsUsesPrefill() throws {
        let pullUp = try exercise("Pull-Up")
        logWorkout(ctx, exercise: pullUp, startedAt: earlier, sets: [(0, nil, .normal, 10, 8)])
        let workout = try WorkoutSession.startEmpty(at: t0, in: ctx)
        let item = try WorkoutSession.addExercise(pullUp, to: workout, in: ctx)
        for row in item.sortedSets {
            try WorkoutSession.deleteSet(row, in: ctx)
        }
        #expect(item.sets.isEmpty)

        try WorkoutSession.addSet(to: item, in: ctx)

        let row = try #require(item.sortedSets.first)
        #expect(item.sets.count == 1)
        #expect(row.setIndex == 0 && row.rowOrder == 0)
        #expect(row.weightKg == 10 && row.reps == 8)
    }

    @Test func addSetBelowEmptyRowUsesPrefill() throws {
        let pullUp = try exercise("Pull-Up")
        logWorkout(ctx, exercise: pullUp, startedAt: earlier, sets: [(0, nil, .normal, 10, 8), (1, nil, .normal, 5, 7)])
        let workout = try WorkoutSession.startEmpty(at: t0, in: ctx)
        let item = try WorkoutSession.addExercise(pullUp, to: workout, in: ctx)
        let last = try #require(item.sortedSets.last)
        last.weightKg = nil
        last.reps = nil

        try WorkoutSession.addSet(to: item, in: ctx)

        let added = try #require(item.sortedSets.last)
        #expect(item.sets.count == 4)
        #expect(added.setIndex == 3)
        // The row above is blank, so the new row is prefilled (set 4 → last time's last set).
        #expect(added.weightKg == 5 && added.reps == 7)
    }

    @Test func addSetInEditModeIsTicked() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let lat = try item("Lat Pulldown", in: workout)

        try WorkoutSession.addSet(to: lat, completedAt: t0, in: ctx)

        let added = try #require(lat.sortedSets.last)
        #expect(added.completedAt == t0)
        #expect(lat.sortedSets.dropLast().allSatisfy { !$0.isCompleted })
    }

    @Test func addSetInFinishedWorkoutPrefillsFromEarlierSessions() throws {
        let pullUp = try exercise("Pull-Up")
        logWorkout(ctx, exercise: pullUp, startedAt: earlier, sets: [(0, nil, .normal, 10, 8)])
        let edited = logWorkout(ctx, exercise: pullUp, startedAt: t0, sets: [(0, nil, .normal, 20, 5)])
        logWorkout(ctx, exercise: pullUp, startedAt: t0.addingTimeInterval(86_400), sets: [(0, nil, .normal, 30, 3)])
        let item = try #require(edited.exercises.first)
        try WorkoutSession.deleteSet(try #require(item.sortedSets.first), in: ctx)

        try WorkoutSession.addSet(to: item, completedAt: edited.startedAt, in: ctx)

        let row = try #require(item.sortedSets.first)
        #expect(row.weightKg == 10 && row.reps == 8)
    }

    // MARK: - Start and duration (History edit)

    @Test func setStartShiftsSetTimesAndKeepsDuration() throws {
        let pullUp = try exercise("Pull-Up")
        let workout = logWorkout(ctx, exercise: pullUp, startedAt: t0, sets: [(0, nil, .normal, 10, 8), (1, nil, .normal, 10, 7)])
        workout.sets[1].completedAt = t0.addingTimeInterval(300)
        let newStart = t0.addingTimeInterval(-86_400 + 1_800)

        try WorkoutSession.setStart(workout, to: newStart, in: ctx)

        #expect(workout.startedAt == newStart)
        #expect(workout.finishedAt == newStart.addingTimeInterval(3600))
        let times = workout.sets.compactMap(\.completedAt).sorted()
        #expect(times == [newStart, newStart.addingTimeInterval(300)])
        #expect(!ctx.hasChanges)
    }

    @Test func setDurationMovesFinish() throws {
        let workout = logWorkout(ctx, exercise: try exercise("Pull-Up"), startedAt: t0, sets: [(0, nil, .normal, 10, 8)])

        try WorkoutSession.setDuration(workout, minutes: 45, in: ctx)
        #expect(workout.finishedAt == t0.addingTimeInterval(45 * 60))
        #expect(workout.durationMinutes == 45)

        try WorkoutSession.setDuration(workout, minutes: -5, in: ctx)
        #expect(workout.finishedAt == t0)
        #expect(workout.durationMinutes == 0)
        #expect(!ctx.hasChanges)
    }

    // MARK: - Replace

    @Test func replaceKeepsSetCountAndPlanUntouched() throws {
        let pullUp = try exercise("Pull-Up")
        logWorkout(ctx, exercise: pullUp, startedAt: earlier, sets: [(0, nil, .normal, 10, 8)])
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let lat = try item("Lat Pulldown", in: workout)
        try tickFilled(lat.sortedSets[0], at: t0, in: ctx)
        lat.repRangeLow = 8
        lat.repRangeHigh = 12
        lat.notes = "Slow negatives"
        let setCountBefore = workout.sets.count

        try WorkoutSession.replaceExercise(lat, with: pullUp, in: ctx)

        #expect(lat.exercise === pullUp)
        #expect(lat.sortOrder == 0)
        #expect(lat.restSeconds == 180)
        #expect(lat.repRangeLow == nil && lat.repRangeHigh == nil)
        #expect(lat.notes == "")
        let rows = lat.sortedSets
        #expect(rows.count == 3)
        #expect(rows.map(\.setIndex) == [0, 1, 2])
        #expect(rows.map(\.rowOrder) == [0, 1, 2])
        #expect(rows.allSatisfy { !$0.isCompleted && $0.exercise === pullUp && $0.targetRestSeconds == 180 })
        #expect(rows.map(\.weightKg) == [10, 10, 10])
        #expect(workout.sets.count == setCountBefore)
        #expect(workout.sortedExercises.first === lat)

        #expect(pull.sortedExercises.first?.exercise?.name == "Lat Pulldown")
        #expect(pull.sortedExercises.first?.restSeconds == 150)
    }

    @Test func replaceWithUnilateralMakesPairs() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let lat = try item("Lat Pulldown", in: workout)
        // A warm-up row does not count toward the kept set count.
        try WorkoutSession.setType(.warmup, for: lat.sortedSets[0], in: ctx)
        try WorkoutSession.addSet(to: lat, in: ctx)

        try WorkoutSession.replaceExercise(lat, with: try exercise("Dumbbell Concentration Curls"), in: ctx)

        let rows = lat.sortedSets
        #expect(rows.count == 6)
        #expect(rows.map(\.setIndex) == [0, 0, 1, 1, 2, 2])
        #expect(rows.map(\.side) == [.left, .right, .left, .right, .left, .right])
        #expect(rows.map(\.rowOrder) == Array(0..<6))
        #expect(rows.allSatisfy { $0.setType == .normal })
        #expect(lat.restSeconds == 60)
    }

    // MARK: - Remove and move

    @Test func removeClosesGaps() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let names = workout.sortedExercises.map { $0.exercise?.name }
        let single = workout.sortedExercises[1]
        let totalSets = workout.sets.count

        try WorkoutSession.remove(single, in: ctx)

        let items = workout.sortedExercises
        #expect(items.count == 9)
        #expect(items.map(\.sortOrder) == Array(0..<9))
        #expect(items.map { $0.exercise?.name } == names.enumerated().filter { $0.offset != 1 }.map(\.element))
        #expect(workout.sets.count == totalSets - 4)
        #expect(try ctx.fetchCount(FetchDescriptor<WorkoutExercise>()) == 9)
        #expect(pull.exercises.count == 10)
    }

    @Test func moveUpDownAndEnds() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let original = workout.sortedExercises
        let first = original[0]
        let second = original[1]
        let last = try #require(original.last)

        try WorkoutSession.move(first, by: 1, in: ctx)
        #expect(workout.sortedExercises[0] === second)
        #expect(workout.sortedExercises[1] === first)

        try WorkoutSession.move(first, by: -1, in: ctx)
        #expect(workout.sortedExercises.map(\.id) == original.map(\.id))

        try WorkoutSession.move(first, by: -1, in: ctx)
        try WorkoutSession.move(last, by: 1, in: ctx)
        #expect(workout.sortedExercises.map(\.id) == original.map(\.id))
        #expect(workout.sortedExercises.map(\.sortOrder) == Array(0..<original.count))
    }

    @Test func moveSkippingJumpsOverSkippedNeighbours() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let items = workout.sortedExercises
        let (a, b, c) = (items[0], items[1], items[2])
        // b is skipped (folded on screen): moving c up swaps it with a, the next unskipped neighbour.
        try WorkoutSession.move(c, by: -1, skipping: { $0 === b }, in: ctx)
        #expect(workout.sortedExercises.prefix(3).map(\.id) == [c.id, b.id, a.id])
        // Nothing unskipped above c any more: no change.
        try WorkoutSession.move(c, by: -1, skipping: { $0 === b }, in: ctx)
        #expect(workout.sortedExercises.prefix(3).map(\.id) == [c.id, b.id, a.id])
    }

    // MARK: - Set types and numbering

    @Test func warmupDoesNotShiftWorkingIndexes() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let lat = try item("Lat Pulldown", in: workout)

        try WorkoutSession.setType(.warmup, for: lat.sortedSets[0], in: ctx)

        #expect(labels(lat) == ["W", "1", "2"])
        #expect(lat.sortedSets.map(\.setIndex) == [0, 0, 1])
        #expect(lat.sortedSets.filter { $0.setType != .warmup }.map(\.setIndex) == [0, 1])

        try WorkoutSession.setType(.drop, for: lat.sortedSets[2], in: ctx)
        #expect(labels(lat) == ["W", "1", "D"])
        #expect(lat.sortedSets.map(\.setIndex) == [0, 0, 1])

        try WorkoutSession.setType(.normal, for: lat.sortedSets[0], in: ctx)
        #expect(labels(lat) == ["1", "2", "D"])
        #expect(lat.sortedSets.map(\.setIndex) == [0, 1, 2])

        // A unilateral pair changes type together.
        let single = try item("Single-Arm Cable Lat Pulldown", in: workout)
        try WorkoutSession.setType(.warmup, for: single.sortedSets[1], in: ctx)
        #expect(labels(single) == ["W", "W", "1 L", "1 R"])
        #expect(single.sortedSets.map(\.setIndex) == [0, 0, 0, 0])
    }

    @Test func deleteSetDeletesPairAndRenumbers() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let single = try item("Single-Arm Cable Lat Pulldown", in: workout)
        let totalSets = workout.sets.count

        try WorkoutSession.deleteSet(single.sortedSets[1], in: ctx)

        #expect(single.sets.count == 2)
        #expect(labels(single) == ["1 L", "1 R"])
        #expect(single.sortedSets.map(\.setIndex) == [0, 0])
        #expect(single.sortedSets.map(\.rowOrder) == [0, 1])
        #expect(workout.sets.count == totalSets - 2)

        let lat = try item("Lat Pulldown", in: workout)
        try WorkoutSession.deleteSet(lat.sortedSets[1], in: ctx)
        #expect(labels(lat) == ["1", "2"])
        #expect(lat.sortedSets.map(\.rowOrder) == [0, 1])
        #expect(try ctx.fetchCount(FetchDescriptor<WorkoutSet>()) == totalSets - 3)
    }

    @Test func labelsAfterADropSetDontSkipANumber() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let lat = try item("Lat Pulldown", in: workout)
        try WorkoutSession.setType(.drop, for: lat.sortedSets[1], in: ctx)
        #expect(lat.sortedSets.map(WorkoutSession.setLabel) == ["1", "D", "2"])
        lat.sortedSets[0].completedAt = t0
        #expect(WorkoutSummary.nextUpLabel(workout) == "Drop set · Lat Pulldown")
        lat.sortedSets[1].completedAt = t0
        #expect(WorkoutSummary.nextUpLabel(workout) == "Set 2 · Lat Pulldown")
    }

    @Test(arguments: [
        (0, Side?.none, SetType.normal, "1"),
        (2, Side?.none, SetType.normal, "3"),
        (1, Side?.some(.left), SetType.normal, "2 L"),
        (1, Side?.some(.right), SetType.normal, "2 R"),
        (0, Side?.none, SetType.warmup, "W"),
        (0, Side?.some(.left), SetType.warmup, "W"),
        (3, Side?.none, SetType.drop, "D"),
        (3, Side?.some(.right), SetType.drop, "D"),
    ])
    func setLabels(setIndex: Int, side: Side?, type: SetType, expected: String) {
        let set = WorkoutSet(exercise: nil, setIndex: setIndex, setType: type, side: side)
        #expect(WorkoutSession.setLabel(set) == expected)
    }
}
