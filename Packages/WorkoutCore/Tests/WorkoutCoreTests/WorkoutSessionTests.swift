import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct WorkoutSessionTests {
    let ctx: ModelContext
    let pull: PlanDay
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    init() throws {
        ctx = try makeContext()
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        pull = try #require(try ctx.fetch(FetchDescriptor<PlanDay>()).first { $0.name == "Pull" })
    }

    // MARK: - Helpers

    private func item(_ name: String, in workout: Workout) throws -> WorkoutExercise {
        try #require(workout.exercises.first { $0.exercise?.name == name })
    }

    private func exercise(_ name: String) throws -> Exercise {
        try #require(try ctx.fetch(FetchDescriptor<Exercise>()).first { $0.name == name })
    }

    // MARK: - Start

    @Test func startCopiesPlan() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)

        #expect(workout.title == "Pull")
        #expect(workout.planDay === pull)
        #expect(workout.startedAt == t0)
        #expect(!workout.isFinished)
        #expect(workout.source == .app)

        let items = workout.sortedExercises
        #expect(items.count == 10)
        #expect(items.map { $0.exercise?.name } == pull.sortedExercises.map { $0.exercise?.name })

        let lat = items[0]
        #expect(lat.exercise?.name == "Lat Pulldown")
        #expect(lat.targetSets == 3)
        #expect(lat.repRangeLow == 8)
        #expect(lat.repRangeHigh == 12)
        #expect(lat.restSeconds == 150)
        #expect(lat.sortedSets.count == 3)
        #expect(lat.sortedSets.map(\.setIndex) == [0, 1, 2])
        #expect(lat.sortedSets.map(\.rowOrder) == [0, 1, 2])
        #expect(lat.sortedSets.allSatisfy { $0.side == nil && $0.targetRestSeconds == 150 })

        let single = items[1]
        #expect(single.exercise?.name == "Single-Arm Cable Lat Pulldown")
        #expect(single.notes == "Per side; rest after both sides")
        let rows = single.sortedSets
        #expect(rows.count == 4)
        #expect(rows.map(\.setIndex) == [0, 0, 1, 1])
        #expect(rows.map(\.side) == [.left, .right, .left, .right])

        let treadmill = items[9]
        #expect(treadmill.exercise?.kind == .cardio)
        #expect(treadmill.sets.count == 1)
        #expect(treadmill.repRangeLow == nil)

        #expect(workout.sets.count == 3 + 4 + 2 + 2 + 2 + 3 + 2 + 2 + 2 + 1)
        #expect(workout.sets.allSatisfy { !$0.isCompleted && $0.workoutExercise?.workout === workout })

        #expect(pull.exercises.count == 10)
        #expect(pull.sortedExercises.first?.targetSets == 3)
    }

    @Test func startWhileUnfinishedThrows() throws {
        try WorkoutSession.start(day: pull, at: t0, in: ctx)
        #expect(throws: WorkoutSessionError.alreadyInProgress) {
            try WorkoutSession.start(day: pull, at: t0, in: ctx)
        }
        #expect(throws: WorkoutSessionError.alreadyInProgress) {
            try WorkoutSession.startEmpty(at: t0, in: ctx)
        }
        #expect(try ctx.fetchCount(FetchDescriptor<Workout>()) == 1)
    }

    @Test func startEmptyHasNoPlanDay() throws {
        let workout = try WorkoutSession.startEmpty(at: t0, in: ctx)
        #expect(workout.title == "Workout")
        #expect(workout.planDay == nil)
        #expect(workout.exercises.isEmpty)
        #expect(try WorkoutSession.unfinished(in: ctx) === workout)
    }

    @Test func startPrefillsFromHistory() throws {
        logWorkout(ctx, exercise: try exercise("Lat Pulldown"), startedAt: t0, sets: [(0, nil, .normal, 70, 10)])
        let workout = try WorkoutSession.start(day: pull, at: t0.addingTimeInterval(86_400), in: ctx)
        let row = try #require(try item("Lat Pulldown", in: workout).sortedSets.first)
        #expect(row.weightKg == 70)
        #expect(row.reps == 10)
    }

    @Test func makeRowsAppendsWithGivenOrder() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let single = try item("Single-Arm Cable Lat Pulldown", in: workout)
        let rows = try WorkoutSession.makeRows(for: single, setIndex: 2, setType: .drop, rowOrder: 4, in: ctx)
        #expect(rows.map(\.side) == [.left, .right])
        #expect(rows.map(\.rowOrder) == [4, 5])
        #expect(rows.allSatisfy { $0.setType == .drop && $0.targetRestSeconds == 90 })
        #expect(single.sets.count == 6)
        #expect(workout.sets.count == 25)
    }

    // MARK: - Tick and rest

    @Test func tickIsSavedToStore() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let row = try #require(try item("Lat Pulldown", in: workout).sortedSets.first)
        try tickFilled(row, at: t0.addingTimeInterval(60), in: ctx)

        let other = ModelContext(ctx.container)
        let ticked = try other.fetch(FetchDescriptor<WorkoutSet>(predicate: #Predicate { $0.completedAt != nil }))
        #expect(ticked.count == 1)
        #expect(ticked.first?.completedAt == t0.addingTimeInterval(60))
    }

    @Test func tickLeftStartsNoRestRightDoes() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let rows = try item("Single-Arm Cable Lat Pulldown", in: workout).sortedSets
        #expect(try tickFilled(rows[0], at: t0, in: ctx) == nil)
        #expect(try tickFilled(rows[1], at: t0.addingTimeInterval(40), in: ctx) == 90)
    }

    @Test func dropSetStartsNoRest() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let lat = try item("Lat Pulldown", in: workout)
        let drop = try #require(
            try WorkoutSession.makeRows(for: lat, setIndex: 3, setType: .drop, rowOrder: 3, in: ctx).first
        )
        #expect(try tickFilled(drop, at: t0, in: ctx) == nil)
        #expect(try tickFilled(lat.sortedSets[0], at: t0.addingTimeInterval(60), in: ctx) == 150)
    }

    @Test func warmupStartsRest() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let lat = try item("Lat Pulldown", in: workout)
        let warmup = try #require(
            try WorkoutSession.makeRows(for: lat, setIndex: 0, setType: .warmup, rowOrder: 3, in: ctx).first
        )
        #expect(try tickFilled(warmup, at: t0, in: ctx) == 150)
    }

    @Test func cardioStartsNoRest() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let treadmill = try item("Treadmill Incline Walk", in: workout)
        treadmill.restSeconds = 60
        let row = try #require(treadmill.sets.first)
        #expect(try tickFilled(row, at: t0, in: ctx) == nil)
    }

    @Test func zeroRestStartsNoRest() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let lat = try item("Lat Pulldown", in: workout)
        lat.restSeconds = 0
        #expect(try tickFilled(lat.sortedSets[0], at: t0, in: ctx) == nil)
    }

    @Test func actualRestRecorded() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let rows = try item("Lat Pulldown", in: workout).sortedSets
        try tickFilled(rows[0], at: t0, in: ctx)
        try tickFilled(rows[1], at: t0.addingTimeInterval(120), in: ctx)
        #expect(rows[0].actualRestSeconds == 120)
        #expect(rows[1].actualRestSeconds == nil)
    }

    @Test func actualRestOverFifteenMinutesIsNil() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let rows = try item("Lat Pulldown", in: workout).sortedSets
        try tickFilled(rows[0], at: t0, in: ctx)
        try tickFilled(rows[1], at: t0.addingTimeInterval(901), in: ctx)
        #expect(rows[0].actualRestSeconds == nil)

        try tickFilled(rows[2], at: t0.addingTimeInterval(901 + 900), in: ctx)
        #expect(rows[1].actualRestSeconds == 900)
    }

    @Test func leftToRightGapNotRecorded() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let lat = try item("Lat Pulldown", in: workout).sortedSets
        let rows = try item("Single-Arm Cable Lat Pulldown", in: workout).sortedSets
        try tickFilled(lat[0], at: t0, in: ctx)
        try tickFilled(rows[0], at: t0.addingTimeInterval(100), in: ctx)
        try tickFilled(rows[1], at: t0.addingTimeInterval(130), in: ctx)
        // The L tick records the rest before the pair; the L→R gap is not rest and overwrites nothing.
        #expect(lat[0].actualRestSeconds == 100)
        #expect(rows[0].actualRestSeconds == nil)

        // The next pair's L tick records the rest after the R row.
        try tickFilled(rows[2], at: t0.addingTimeInterval(220), in: ctx)
        #expect(rows[1].actualRestSeconds == 90)
    }

    /// A tick made on the Watch can arrive after later ones were saved.
    @Test func tickArrivingLateRecordsTheRestOnBothSides() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let rows = try item("Lat Pulldown", in: workout).sortedSets
        try tickFilled(rows[0], at: t0, in: ctx)
        try tickFilled(rows[2], at: t0.addingTimeInterval(300), in: ctx)
        try tickFilled(rows[1], at: t0.addingTimeInterval(100), in: ctx)
        #expect(rows[0].actualRestSeconds == 100)
        #expect(rows[1].actualRestSeconds == 200)
        #expect(rows[2].actualRestSeconds == nil)
    }

    @Test func rightTickArrivingLateLeavesNoRestOnTheLeft() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let rows = try item("Single-Arm Cable Lat Pulldown", in: workout).sortedSets
        try tickFilled(rows[0], at: t0, in: ctx)
        try tickFilled(rows[2], at: t0.addingTimeInterval(120), in: ctx)
        try tickFilled(rows[1], at: t0.addingTimeInterval(30), in: ctx)
        #expect(rows[0].actualRestSeconds == nil)
        #expect(rows[1].actualRestSeconds == 90)
    }

    @Test func movingATickEarlierCorrectsTheRests() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let rows = try item("Lat Pulldown", in: workout).sortedSets
        try tickFilled(rows[0], at: t0.addingTimeInterval(100), in: ctx)
        try tickFilled(rows[1], at: t0.addingTimeInterval(300), in: ctx)
        try tickFilled(rows[1], at: t0.addingTimeInterval(40), in: ctx)
        #expect(rows[0].actualRestSeconds == nil)
        #expect(rows[1].actualRestSeconds == 60)
    }

    @Test func canTickNeedsRepsForStrength() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let row = try #require(try item("Lat Pulldown", in: workout).sortedSets.first)
        row.weightKg = 70
        row.reps = nil
        #expect(!WorkoutSession.canTick(row))
        row.weightKg = nil
        row.reps = 12
        #expect(WorkoutSession.canTick(row), "no weight is bodyweight")
    }

    @Test func canTickNeedsMinutesForCardio() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let row = try #require(try item("Treadmill Incline Walk", in: workout).sets.first)
        row.durationMinutes = nil
        row.speedKmh = 5.5
        #expect(!WorkoutSession.canTick(row))
        row.durationMinutes = 15
        #expect(WorkoutSession.canTick(row))
    }

    @Test func tickWithoutValuesThrowsAndChangesNothing() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let row = try #require(try item("Lat Pulldown", in: workout).sortedSets.first)
        row.reps = nil
        try ctx.save()
        #expect(throws: WorkoutSessionError.missingValues) {
            try WorkoutSession.tick(row, at: t0, in: ctx)
        }
        #expect(!row.isCompleted)
        #expect(!ctx.hasChanges)
        let other = ModelContext(ctx.container)
        #expect(try other.fetchCount(FetchDescriptor<WorkoutSet>(predicate: #Predicate { $0.completedAt != nil })) == 0)
    }

    @Test func untickClearsCompletionAndRest() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let rows = try item("Lat Pulldown", in: workout).sortedSets
        try tickFilled(rows[0], at: t0, in: ctx)
        try tickFilled(rows[1], at: t0.addingTimeInterval(120), in: ctx)
        try WorkoutSession.untick(rows[0], in: ctx)
        #expect(rows[0].completedAt == nil)
        #expect(rows[0].actualRestSeconds == nil)
        #expect(rows[1].isCompleted)
    }

    // MARK: - Finish and discard

    @Test func finishDeletesUntickedAndEmpty() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let rows = try item("Lat Pulldown", in: workout).sortedSets
        try tickFilled(rows[0], at: t0.addingTimeInterval(60), in: ctx)
        try tickFilled(rows[1], at: t0.addingTimeInterval(240), in: ctx)

        try WorkoutSession.finish(workout, at: t0.addingTimeInterval(30 * 60), in: ctx)

        #expect(workout.isFinished)
        #expect(workout.finishedAt == t0.addingTimeInterval(30 * 60))
        #expect(workout.durationMinutes == 30)
        #expect(workout.exercises.count == 1)
        #expect(workout.sets.count == 2)
        #expect(try ctx.fetchCount(FetchDescriptor<WorkoutExercise>()) == 1)
        #expect(try ctx.fetchCount(FetchDescriptor<WorkoutSet>()) == 2)
        #expect(try WorkoutSession.unfinished(in: ctx) == nil)
        #expect(pull.exercises.count == 10)
    }

    @Test func finishRoundsDuration() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        try tickFilled(try item("Lat Pulldown", in: workout).sortedSets[0], at: t0, in: ctx)
        try WorkoutSession.finish(workout, at: t0.addingTimeInterval(30 * 60 + 30), in: ctx)
        #expect(workout.durationMinutes == 31)
    }

    @Test func finishSoonAfterLastTickEndsNow() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let lastTick = t0.addingTimeInterval(40 * 60)
        try tickFilled(try item("Lat Pulldown", in: workout).sortedSets[0], at: lastTick, in: ctx)

        let at = lastTick.addingTimeInterval(10 * 60)
        try WorkoutSession.finish(workout, at: at, in: ctx)

        #expect(workout.finishedAt == at)
        #expect(workout.durationMinutes == 50)
    }

    @Test func finishLongAfterLastTickEndsAtLastTick() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let rows = try item("Lat Pulldown", in: workout).sortedSets
        try tickFilled(rows[0], at: t0.addingTimeInterval(5 * 60), in: ctx)
        let lastTick = t0.addingTimeInterval(45 * 60)
        try tickFilled(rows[1], at: lastTick, in: ctx)

        // Forgotten overnight: finished 20 hours after the last tick.
        try WorkoutSession.finish(workout, at: lastTick.addingTimeInterval(20 * 60 * 60), in: ctx)

        #expect(workout.finishedAt == lastTick)
        #expect(workout.durationMinutes == 45)
    }

    @Test func finishWithNothingTickedThrows() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        #expect(throws: WorkoutSessionError.nothingLogged) {
            try WorkoutSession.finish(workout, at: t0.addingTimeInterval(600), in: ctx)
        }
        #expect(!workout.isFinished)
        #expect(workout.durationMinutes == nil)
        #expect(workout.sets.count == 23)
        #expect(try WorkoutSession.unfinished(in: ctx) === workout)
    }

    @Test func finishOrDiscardDeletesAWorkoutWithNothingTicked() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)

        let finished = try WorkoutSession.finishOrDiscard(workout, at: t0.addingTimeInterval(600), in: ctx)

        #expect(!finished)
        #expect(try ctx.fetchCount(FetchDescriptor<Workout>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<WorkoutSet>()) == 0)
    }

    /// The user chose Discard because nothing was logged, and then a set ticked on the Watch arrived.
    @Test func finishOrDiscardKeepsASetTickedMeanwhile() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        let row = try item("Lat Pulldown", in: workout).sortedSets[0]
        try tickFilled(row, at: t0.addingTimeInterval(300), in: ctx)

        let end = t0.addingTimeInterval(600)
        let finished = try WorkoutSession.finishOrDiscard(workout, at: end, in: ctx)

        #expect(finished)
        let kept = try #require(try ctx.fetch(FetchDescriptor<Workout>()).first)
        #expect(kept.finishedAt == end)
        #expect(kept.sets.map(\.completedAt) == [t0.addingTimeInterval(300)])
    }

    @Test func discardDeletesEverything() throws {
        let workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        try tickFilled(try item("Lat Pulldown", in: workout).sortedSets[0], at: t0, in: ctx)
        try WorkoutSession.discard(workout, in: ctx)

        #expect(try ctx.fetchCount(FetchDescriptor<Workout>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<WorkoutExercise>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<WorkoutSet>()) == 0)
        #expect(try WorkoutSession.unfinished(in: ctx) == nil)
        #expect(try ctx.fetchCount(FetchDescriptor<PlanExercise>()) > 0)
        try WorkoutSession.start(day: pull, at: t0, in: ctx)
    }
}
