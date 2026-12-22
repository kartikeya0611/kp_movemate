import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct PrefillTests {
    let ctx: ModelContext
    let lat: Exercise
    let day0 = Date(timeIntervalSince1970: 1_700_000_000)

    init() throws {
        ctx = try makeContext()
        lat = Exercise(
            name: "Lat Pulldown", primaryMuscles: ["Lats"], equipment: "cable",
            formCues: [], isUnilateral: false, defaultRestSeconds: 90
        )
        ctx.insert(lat)
    }

    private func values(
        _ index: Int, side: Side? = nil, type: SetType = .normal, from prev: [WorkoutSet]
    ) -> SetValues {
        Prefill.values(setIndex: index, side: side, setType: type, from: prev)
    }

    @Test func sameIndexMatches() throws {
        logWorkout(ctx, exercise: lat, startedAt: day0, sets: [
            (0, nil, .normal, 60, 10), (1, nil, .normal, 65, 8),
        ])
        let prev = try Prefill.previousSets(for: lat, in: ctx)
        #expect(values(0, from: prev) == SetValues(weightKg: 60, reps: 10))
        #expect(values(1, from: prev) == SetValues(weightKg: 65, reps: 8))
    }

    @Test func fewerPreviousSetsUsesLast() throws {
        logWorkout(ctx, exercise: lat, startedAt: day0, sets: [
            (0, nil, .normal, 60, 10), (1, nil, .normal, 65, 8),
        ])
        let prev = try Prefill.previousSets(for: lat, in: ctx)
        #expect(values(2, from: prev) == SetValues(weightKg: 65, reps: 8))
    }

    @Test func nilSideHistoryFillsBothSides() throws {
        logWorkout(ctx, exercise: lat, startedAt: day0, sets: [(0, nil, .normal, 20, 12)])
        let prev = try Prefill.previousSets(for: lat, in: ctx)
        #expect(values(0, side: .left, from: prev) == SetValues(weightKg: 20, reps: 12))
        #expect(values(0, side: .right, from: prev) == SetValues(weightKg: 20, reps: 12))
    }

    @Test func sideSpecificWinsOverNil() throws {
        logWorkout(ctx, exercise: lat, startedAt: day0, sets: [
            (0, nil, .normal, 20, 12), (0, .left, .normal, 22, 10), (0, .right, .normal, 18, 9),
        ])
        let prev = try Prefill.previousSets(for: lat, in: ctx)
        #expect(values(0, side: .left, from: prev) == SetValues(weightKg: 22, reps: 10))
        #expect(values(0, side: .right, from: prev) == SetValues(weightKg: 18, reps: 9))
        #expect(values(0, side: nil, from: prev) == SetValues(weightKg: 20, reps: 12))
    }

    @Test func warmupsNotUsedForWorkingRows() throws {
        logWorkout(ctx, exercise: lat, startedAt: day0, sets: [
            (0, nil, .warmup, 30, 12), (0, nil, .normal, 60, 10),
        ])
        let prev = try Prefill.previousSets(for: lat, in: ctx)
        #expect(values(0, from: prev) == SetValues(weightKg: 60, reps: 10))
        #expect(values(0, type: .warmup, from: prev) == SetValues(weightKg: 30, reps: 12))
        #expect(values(1, type: .warmup, from: prev) == .empty)
    }

    @Test func dropRowsUseWorkingRules() throws {
        logWorkout(ctx, exercise: lat, startedAt: day0, sets: [
            (0, nil, .normal, 60, 10), (1, nil, .drop, 45, 12),
        ])
        let prev = try Prefill.previousSets(for: lat, in: ctx)
        #expect(values(1, type: .drop, from: prev) == SetValues(weightKg: 45, reps: 12))
    }

    @Test func unfinishedWorkoutIgnored() throws {
        logWorkout(ctx, exercise: lat, startedAt: day0, sets: [(0, nil, .normal, 50, 10)])
        logWorkout(
            ctx, exercise: lat, startedAt: day0.addingTimeInterval(86_400),
            sets: [(0, nil, .normal, 99, 1)], finished: false
        )
        let prev = try Prefill.previousSets(for: lat, in: ctx)
        #expect(values(0, from: prev) == SetValues(weightKg: 50, reps: 10))
    }

    @Test func uncompletedSetsIgnored() throws {
        let w = logWorkout(ctx, exercise: lat, startedAt: day0, sets: [
            (0, nil, .normal, 50, 10), (1, nil, .normal, 55, 8),
        ])
        w.sets.first { $0.setIndex == 1 }?.completedAt = nil
        let prev = try Prefill.previousSets(for: lat, in: ctx)
        #expect(prev.count == 1)
    }

    @Test func adHocWorkoutCounts() throws {
        let w = logWorkout(ctx, exercise: lat, startedAt: day0, sets: [(0, nil, .normal, 40, 12)])
        #expect(w.planDay == nil)
        let prev = try Prefill.previousSets(for: lat, in: ctx)
        #expect(values(0, from: prev) == SetValues(weightKg: 40, reps: 12))
    }

    @Test func mostRecentWorkoutWins() throws {
        logWorkout(ctx, exercise: lat, startedAt: day0.addingTimeInterval(86_400), sets: [(0, nil, .normal, 70, 8)])
        logWorkout(ctx, exercise: lat, startedAt: day0, sets: [(0, nil, .normal, 50, 10)])
        let prev = try Prefill.previousSets(for: lat, in: ctx)
        #expect(values(0, from: prev) == SetValues(weightKg: 70, reps: 8))
    }

    @Test func otherExercisesIgnored() throws {
        let row = Exercise(
            name: "Row", primaryMuscles: ["Back"], equipment: "cable",
            formCues: [], isUnilateral: false, defaultRestSeconds: 90
        )
        ctx.insert(row)
        logWorkout(ctx, exercise: row, startedAt: day0, sets: [(0, nil, .normal, 80, 10)])
        #expect(try Prefill.previousSets(for: lat, in: ctx).isEmpty)
    }

    @Test func warmupOnlySessionSkipped() throws {
        logWorkout(ctx, exercise: lat, startedAt: day0, sets: [(0, nil, .normal, 50, 10)])
        logWorkout(ctx, exercise: lat, startedAt: day0.addingTimeInterval(86_400), sets: [(0, nil, .warmup, 20, 12)])
        let prev = try Prefill.previousSets(for: lat, in: ctx)
        #expect(values(0, from: prev) == SetValues(weightKg: 50, reps: 10))
    }

    @Test func blankTickedSetsIgnored() throws {
        logWorkout(ctx, exercise: lat, startedAt: day0, sets: [(0, nil, .normal, 50, 10)])
        // A row added while editing History starts ticked and may stay blank.
        logWorkout(ctx, exercise: lat, startedAt: day0.addingTimeInterval(86_400), sets: [(0, nil, .normal, nil, nil)])
        let prev = try Prefill.previousSets(for: lat, in: ctx)
        #expect(prev.count == 1)
        #expect(values(0, from: prev) == SetValues(weightKg: 50, reps: 10))
    }

    @Test func blankTickedCardioSetsIgnored() throws {
        let walk = Exercise(
            name: "Treadmill", primaryMuscles: ["Cardio"], equipment: "machine",
            formCues: [], isUnilateral: false, defaultRestSeconds: 0
        )
        ctx.insert(walk)
        for (offset, minutes) in [(0.0, 15.0 as Double?), (86_400.0, nil)] {
            let start = day0.addingTimeInterval(offset)
            let w = Workout(planDay: nil, title: "Cardio", startedAt: start, finishedAt: start.addingTimeInterval(900), source: .app)
            ctx.insert(w)
            let set = WorkoutSet(exercise: walk, setIndex: 0, durationMinutes: minutes, speedKmh: 5.5, completedAt: start)
            ctx.insert(set)
            set.workout = w
        }
        let prev = try Prefill.previousSets(for: walk, in: ctx)
        #expect(values(0, from: prev) == SetValues(durationMinutes: 15, speedKmh: 5.5))
    }

    @Test func beforeSkipsTheEditedAndLaterWorkouts() throws {
        logWorkout(ctx, exercise: lat, startedAt: day0, sets: [(0, nil, .normal, 50, 10)])
        let edited = logWorkout(ctx, exercise: lat, startedAt: day0.addingTimeInterval(86_400), sets: [(0, nil, .normal, 60, 9)])
        logWorkout(ctx, exercise: lat, startedAt: day0.addingTimeInterval(2 * 86_400), sets: [(0, nil, .normal, 70, 8)])

        let prev = try Prefill.previousSets(for: lat, before: edited.startedAt, in: ctx)
        #expect(values(0, from: prev) == SetValues(weightKg: 50, reps: 10))
        // Without a cutoff the newest session wins, as before.
        let latest = try Prefill.previousSets(for: lat, in: ctx)
        #expect(values(0, from: latest) == SetValues(weightKg: 70, reps: 8))
    }

    @Test func beforeWithNoEarlierHistoryIsEmpty() throws {
        let only = logWorkout(ctx, exercise: lat, startedAt: day0, sets: [(0, nil, .normal, 50, 10)])
        #expect(try Prefill.previousSets(for: lat, before: only.startedAt, in: ctx).isEmpty)
    }

    @Test func sameSetTypePreferred() throws {
        logWorkout(ctx, exercise: lat, startedAt: day0, sets: [
            (0, nil, .normal, 100, 8), (1, nil, .normal, 100, 8), (2, nil, .normal, 100, 8),
            (3, nil, .drop, 60, 10),
        ])
        let prev = try Prefill.previousSets(for: lat, in: ctx)
        #expect(values(3, type: .normal, from: prev) == SetValues(weightKg: 100, reps: 8))
        #expect(values(3, type: .drop, from: prev) == SetValues(weightKg: 60, reps: 10))
        // No drop at index 1 last time, but a drop exists: a drop row takes the last drop.
        #expect(values(1, type: .drop, from: prev) == SetValues(weightKg: 60, reps: 10))
    }

    @Test func dropRowWithoutDropHistoryUsesWorkingSet() throws {
        logWorkout(ctx, exercise: lat, startedAt: day0, sets: [(0, nil, .normal, 60, 10), (1, nil, .normal, 65, 8)])
        let prev = try Prefill.previousSets(for: lat, in: ctx)
        #expect(values(1, type: .drop, from: prev) == SetValues(weightKg: 65, reps: 8))
    }

    @Test func newestWorkoutWithoutThisExerciseSkipped() throws {
        let row = Exercise(
            name: "Row", primaryMuscles: ["Back"], equipment: "cable",
            formCues: [], isUnilateral: false, defaultRestSeconds: 90
        )
        ctx.insert(row)
        logWorkout(ctx, exercise: lat, startedAt: day0, sets: [(0, nil, .normal, 50, 10)])
        logWorkout(ctx, exercise: row, startedAt: day0.addingTimeInterval(86_400), sets: [(0, nil, .normal, 80, 10)])
        let prev = try Prefill.previousSets(for: lat, in: ctx)
        #expect(values(0, from: prev) == SetValues(weightKg: 50, reps: 10))
    }

    @Test func cardioValues() throws {
        let walk = Exercise(
            name: "Treadmill", primaryMuscles: ["Cardio"], equipment: "machine",
            formCues: [], isUnilateral: false, defaultRestSeconds: 0
        )
        ctx.insert(walk)
        let w = Workout(planDay: nil, title: "Cardio", startedAt: day0, finishedAt: day0.addingTimeInterval(900), source: .app)
        ctx.insert(w)
        let set = WorkoutSet(
            exercise: walk, setIndex: 0, durationMinutes: 15, speedKmh: 5.5,
            inclinePercent: 2, completedAt: day0
        )
        ctx.insert(set)
        set.workout = w
        let prev = try Prefill.previousSets(for: walk, in: ctx)
        let expected = SetValues(durationMinutes: 15, speedKmh: 5.5, inclinePercent: 2)
        #expect(values(0, from: prev) == expected)
        #expect(values(3, from: prev) == expected)
    }

    @Test func noHistoryIsEmpty() throws {
        let prev = try Prefill.previousSets(for: lat, in: ctx)
        #expect(prev.isEmpty)
        #expect(values(0, from: prev) == .empty)
    }

    @Test func previousTextFormats() {
        #expect(Prefill.previousText(SetValues(weightKg: 70, reps: 10), kind: .strength) == "70×10")
        #expect(Prefill.previousText(SetValues(weightKg: 72.5, reps: 8), kind: .strength) == "72.5×8")
        #expect(Prefill.previousText(SetValues(weightKg: nil, reps: 12), kind: .strength) == "BW×12")
        #expect(Prefill.previousText(SetValues(durationMinutes: 15, speedKmh: 5.5), kind: .cardio) == "15 min · 5.5")
        #expect(Prefill.previousText(.empty, kind: .strength) == "—")
        #expect(Prefill.previousText(.empty, kind: .cardio) == "—")
    }
}
