import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct ExerciseProgressTests {
    let ctx: ModelContext
    let press: Exercise
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    init() throws {
        ctx = try makeContext()
        press = Self.makeExercise("Test Press", in: ctx)
    }

    private static func makeExercise(_ name: String, muscles: [String] = ["chest"], in ctx: ModelContext) -> Exercise {
        let exercise = Exercise(
            name: name, primaryMuscles: muscles, equipment: "cable",
            formCues: [], isUnilateral: false, defaultRestSeconds: 90
        )
        ctx.insert(exercise)
        return exercise
    }

    private func day(_ number: Int) -> Date {
        t0.addingTimeInterval(Double(number) * 86_400)
    }

    /// One finished workout of `press` on the given day, with normal sets `(kg, reps)`.
    @discardableResult
    private func log(day number: Int, _ sets: [(Double?, Int?)]) -> Workout {
        logWorkout(ctx, exercise: press, startedAt: day(number), sets: sets.enumerated().map {
            ($0.offset, nil, .normal, $0.element.0, $0.element.1)
        })
    }

    private func read() throws -> ExerciseProgress {
        try ctx.save()
        return try #require(try ProgressReader.exercise(id: press.id, in: ctx))
    }

    @Test func recordsAreStrictlyBetterAndTheFirstTimeIsNone() throws {
        log(day: 0, [(50, 10)])
        log(day: 1, [(50, 12)])
        log(day: 2, [(50, 12)])
        let last = log(day: 3, [(52.5, 8)])

        var progress = try read()
        #expect(progress.exerciseID == press.id)
        #expect(progress.name == "Test Press")
        #expect(progress.measure == .weight)
        #expect(progress.sessions.map(\.date) == [day(0), day(1), day(2), day(3)])
        #expect(progress.sessions.map(\.isRecord) == [false, true, false, true])
        #expect(progress.best?.id == last.id)
        #expect(progress.best.map(progress.resultText) == "52.5 kg × 8")

        ctx.delete(last)
        progress = try read()
        #expect(progress.best?.date == day(1))
    }

    @Test func onlyCountedSetsAreRead() throws {
        let workout = logWorkout(ctx, exercise: press, startedAt: day(0), sets: [
            (0, nil, .warmup, 100, 10),
            (0, nil, .normal, 90, 10),
            (1, nil, .normal, 80, 0),
            (2, nil, .normal, 70, nil),
            (3, nil, .normal, 50, 10),
        ])
        workout.exercises[0].sortedSets[1].completedAt = nil
        logWorkout(ctx, exercise: press, startedAt: day(1), sets: [(0, nil, .normal, 120, 5)], finished: false)

        let progress = try read()
        #expect(progress.sessions.map(\.id) == [workout.id])
        #expect(progress.best?.bestSet == BestSet(weightKg: 50, reps: 10))
        #expect(progress.best?.totalReps == 10)
    }

    @Test func leftRightAndDropSetsCount() throws {
        logWorkout(ctx, exercise: press, startedAt: day(0), sets: [
            (0, .left, .normal, 20, 10),
            (0, .right, .normal, 22, 10),
            (1, nil, .drop, 15, 12),
        ])
        let session = try #require(try read().sessions.first)
        #expect(session.bestSet == BestSet(weightKg: 22, reps: 10))
        #expect(session.totalReps == 32)
    }

    @Test func strengthIsTheHighestOfTheWorkoutsSets() throws {
        log(day: 0, [(55, 10), (52.5, 15)])
        let session = try #require(try read().sessions.first)
        #expect(session.bestSet == BestSet(weightKg: 55, reps: 10))
        #expect(session.strength == 78.75)
    }

    @Test func withoutWeightTotalRepsAreCompared() throws {
        log(day: 0, [(nil, 9), (nil, 7), (0, 5)])
        log(day: 1, [(nil, 9), (nil, 8), (nil, 7)])

        let progress = try read()
        #expect(progress.measure == .totalReps)
        #expect(progress.sessions.map(\.totalReps) == [21, 24])
        #expect(progress.sessions.map(\.isRecord) == [false, true])
        #expect(progress.best?.date == day(1))
        #expect(progress.best.map(progress.resultText) == "24 reps")
        #expect(progress.chartSessions == progress.sessions)
    }

    @Test func oneRepIsSingular() throws {
        log(day: 0, [(nil, 1)])
        let progress = try read()
        #expect(progress.best.map(progress.resultText) == "1 rep")
    }

    @Test func onceWeightedItIsJudgedByWeight() throws {
        log(day: 0, [(nil, 8)])
        log(day: 1, [(nil, 12)])
        log(day: 2, [(10, 5)])
        log(day: 3, [(nil, 20)])

        let progress = try read()
        #expect(progress.measure == .weight)
        #expect(progress.sessions.map(\.isRecord) == [false, false, true, false])
        #expect(progress.best?.date == day(2))
        #expect(progress.sessions.count == 4)
        #expect(progress.chartSessions.map(\.date) == [day(2)])
    }

    @Test func twoSlotsInOneWorkoutAreOneSession() throws {
        let workout = log(day: 0, [(50, 10)])
        let again = WorkoutExercise(
            exercise: press, sortOrder: 1, targetSets: 1,
            repRangeLow: nil, repRangeHigh: nil, restSeconds: 90, notes: ""
        )
        ctx.insert(again)
        again.workout = workout
        let set = WorkoutSet(exercise: press, setIndex: 0, weightKg: 60, reps: 6, completedAt: day(0))
        ctx.insert(set)
        set.workout = workout
        set.workoutExercise = again

        let progress = try read()
        #expect(progress.sessions.count == 1)
        #expect(progress.best?.bestSet == BestSet(weightKg: 60, reps: 6))
        #expect(progress.best?.totalReps == 16)
    }

    @Test func recordsFollowStartTimeNotSavingOrder() throws {
        log(day: 2, [(60, 10)])
        try ctx.save()
        log(day: 0, [(50, 10)])
        try ctx.save()
        log(day: 1, [(70, 10)])

        let progress = try read()
        #expect(progress.sessions.map(\.date) == [day(0), day(1), day(2)])
        #expect(progress.sessions.map(\.isRecord) == [false, true, false])
    }

    @Test func sameStartTimeIsOrderedByID() throws {
        let ids = [log(day: 0, [(50, 10)]), log(day: 0, [(60, 10)]), log(day: 0, [(55, 10)])].map(\.id)
        #expect(try read().sessions.map(\.id) == ids.sorted { $0.uuidString < $1.uuidString })
    }

    @Test func chartShowsTheLatestThirty() throws {
        for number in 0..<31 {
            log(day: number, [(50, 10)])
        }
        let progress = try read()
        #expect(progress.sessions.count == 31)
        #expect(progress.chartSessions.count == 30)
        #expect(progress.chartSessions.first?.date == day(1))
        #expect(progress.chartSessions.last?.date == day(30))
    }

    @Test func aNewReadFollowsAnEdit() throws {
        let workout = log(day: 0, [(50, 10)])
        #expect(try read().best?.bestSet == BestSet(weightKg: 50, reps: 10))
        workout.sets[0].weightKg = 45
        #expect(try read().best?.bestSet == BestSet(weightKg: 45, reps: 10))
    }

    @Test func otherExercisesAreLeftOut() throws {
        let other = Self.makeExercise("Test Row", in: ctx)
        logWorkout(ctx, exercise: other, startedAt: day(0), sets: [(0, nil, .normal, 90, 10)])

        let progress = try read()
        #expect(progress.sessions.isEmpty)
        #expect(progress.best == nil)
        #expect(progress.chartSessions.isEmpty)
    }

    @Test func cardioAndUnknownExercisesGiveNothing() throws {
        let walk = Self.makeExercise("Test Walk", muscles: ["cardio"], in: ctx)
        logWorkout(ctx, exercise: walk, startedAt: day(0), sets: [(0, nil, .normal, nil, 10)])
        try ctx.save()
        #expect(try ProgressReader.exercise(id: walk.id, in: ctx) == nil)
        #expect(try ProgressReader.exercise(id: UUID(), in: ctx) == nil)
    }

    @Test func readsAStoreFileOnDisk() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "test.store")
        let writer = ModelContext(try WorkoutStore.makeContainer(url: url))
        let exercise = Self.makeExercise("Test Press", in: writer)
        logWorkout(writer, exercise: exercise, startedAt: day(0), sets: [(0, nil, .normal, 50, 10)])
        logWorkout(writer, exercise: exercise, startedAt: day(1), sets: [(0, nil, .normal, 55, 10)])
        try writer.save()

        let reader = ModelContext(try WorkoutStore.makeContainer(url: url))
        let progress = try #require(try ProgressReader.exercise(id: exercise.id, in: reader))

        #expect(progress.sessions.map(\.isRecord) == [false, true])
        #expect(progress.best?.bestSet == BestSet(weightKg: 55, reps: 10))
    }
}
