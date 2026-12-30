import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct ProgressListTests {
    let ctx: ModelContext
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    init() throws {
        ctx = try makeContext()
    }

    private func day(_ number: Int) -> Date {
        t0.addingTimeInterval(Double(number) * 86_400)
    }

    @discardableResult
    private func addDay(_ name: String, order: Int, _ exercises: [Exercise], in context: ModelContext? = nil) -> PlanDay {
        let context = context ?? ctx
        let planDay = PlanDay(name: name, sortOrder: order, notes: nil)
        context.insert(planDay)
        for (position, exercise) in exercises.enumerated() {
            let item = PlanExercise(
                exercise: exercise, sortOrder: position, targetSets: 3,
                repRangeLow: 8, repRangeHigh: 12, restSeconds: 90, notes: ""
            )
            context.insert(item)
            item.planDay = planDay
        }
        return planDay
    }

    @discardableResult
    private func log(
        _ exercise: Exercise, on number: Int, kg: Double? = 50, reps: Int? = 10,
        type: SetType = .normal, finished: Bool = true
    ) -> Workout {
        logWorkout(ctx, exercise: exercise, startedAt: day(number), sets: [(0, nil, type, kg, reps)], finished: finished)
    }

    private func days() throws -> [ProgressDay] {
        try ctx.save()
        return try ProgressReader.days(in: ctx)
    }

    private func rows(_ id: ProgressDay.ID) throws -> [ProgressRow] {
        try ctx.save()
        return try ProgressReader.rows(for: id, in: ctx)
    }

    private func suggested() throws -> ProgressDay.ID? {
        try ctx.save()
        return try ProgressReader.suggestedDay(in: ctx)
    }

    @Test func anEmptyStoreHasNoDays() throws {
        #expect(try days().isEmpty)
        #expect(try suggested() == nil)
        #expect(try rows(.other).isEmpty)
        #expect(try rows(.planDay(UUID())).isEmpty)
    }

    @Test func daysAndRowsAreInPlanOrder() throws {
        let press = makeExercise("Test Press", in: ctx)
        let row = makeExercise("Test Row", in: ctx)
        let curl = makeExercise("Test Curl", in: ctx)
        let walk = makeExercise("Test Walk", muscles: ["cardio"], in: ctx)
        let second = addDay("Test B", order: 1, [curl])
        let first = addDay("Test A", order: 0, [walk, row, press, row])
        log(press, on: 0, kg: 55, reps: 8)
        log(press, on: 1, kg: 50, reps: 12)

        #expect(try days() == [
            .init(id: .planDay(first.id), name: "Test A"),
            .init(id: .planDay(second.id), name: "Test B"),
        ])
        #expect(try rows(.planDay(first.id)) == [
            .init(id: row.id, name: "Test Row", best: nil),
            .init(id: press.id, name: "Test Press", best: "55 kg × 8"),
        ])
    }

    @Test func otherHoldsWhatWasDoneOutsideThePlan() throws {
        let press = makeExercise("Test Press", in: ctx)
        let row = makeExercise("Test Row", in: ctx)
        let curl = makeExercise("Test Curl", in: ctx)
        let walk = makeExercise("Test Walk", muscles: ["cardio"], in: ctx)
        let planDay = addDay("Test A", order: 0, [press])
        log(press, on: 0)
        log(row, on: 1, kg: nil, reps: 9)
        log(curl, on: 2, kg: 10, reps: 12)
        log(walk, on: 3, kg: nil, reps: 10)

        #expect(try days() == [
            .init(id: .planDay(planDay.id), name: "Test A"),
            .init(id: .other, name: "Other"),
        ])
        #expect(try rows(.other) == [
            .init(id: curl.id, name: "Test Curl", best: "10 kg × 12"),
            .init(id: row.id, name: "Test Row", best: "9 reps"),
        ])
    }

    @Test func otherNeedsACountedSet() throws {
        let row = makeExercise("Test Row", in: ctx)
        _ = makeExercise("Test Unused", in: ctx)
        log(row, on: 0, type: .warmup)
        log(row, on: 1, reps: 0)
        log(row, on: 2, reps: nil)
        log(row, on: 3, finished: false)
        log(row, on: 4).sets[0].completedAt = nil

        #expect(try days().isEmpty)
        #expect(try rows(.other).isEmpty)
    }

    @Test func otherFindsACountedSetBehindManyWarmUps() throws {
        let row = makeExercise("Test Row", in: ctx)
        for number in 0..<45 {
            log(row, on: number, type: .warmup)
        }
        log(row, on: 45)

        #expect(try days().map(\.id) == [.other])
    }

    @Test func otherGoesWithItsOnlyWorkout() throws {
        let row = makeExercise("Test Row", in: ctx)
        let workout = log(row, on: 0)
        #expect(try days().map(\.id) == [.other])

        ctx.delete(workout)

        #expect(try days().isEmpty)
    }

    @Test func hasExercisesOnlyWhenTheListWouldShowSome() throws {
        func hasExercises() throws -> Bool {
            try ctx.save()
            return try ProgressReader.overview(now: day(10), in: ctx).hasExercises
        }
        let press = makeExercise("Test Press", in: ctx)
        let walk = makeExercise("Test Walk", muscles: ["cardio"], in: ctx)
        #expect(try hasExercises() == false)

        log(walk, on: 0, kg: nil, reps: nil)
        #expect(try hasExercises() == false, "only cardio done")

        addDay("Test A", order: 0, [walk])
        #expect(try hasExercises() == false, "only cardio planned and done")

        let workout = log(press, on: 1)
        #expect(try hasExercises(), "done outside the plan")

        ctx.delete(workout)
        #expect(try hasExercises() == false)

        addDay("Test B", order: 1, [walk, press])
        #expect(try hasExercises(), "planned, not done yet")
    }

    @Test func theLastWorkoutsDayIsSuggested() throws {
        let press = makeExercise("Test Press", in: ctx)
        let first = addDay("Test A", order: 0, [press])
        let second = addDay("Test B", order: 1, [press])
        #expect(try suggested() == .planDay(first.id))

        log(press, on: 1).planDay = second
        log(press, on: 0).planDay = first
        log(press, on: 2, finished: false).planDay = first
        #expect(try suggested() == .planDay(second.id))

        try PlanEditor.deleteDay(second, in: ctx)
        #expect(try suggested() == .planDay(first.id))
    }

    @Test func aLastWorkoutWithoutAPlanDaySuggestsTheFirst() throws {
        let press = makeExercise("Test Press", in: ctx)
        let first = addDay("Test A", order: 0, [press])
        let second = addDay("Test B", order: 1, [press])
        log(press, on: 0).planDay = second
        log(press, on: 1)

        #expect(try suggested() == .planDay(first.id))
    }

    @Test func aDayWithOnlyCardioIsLeftOut() throws {
        let press = makeExercise("Test Press", in: ctx)
        let walk = makeExercise("Test Walk", muscles: ["cardio"], in: ctx)
        let cardio = addDay("Test Cardio", order: 0, [walk])
        addDay("Test Empty", order: 1, [])
        #expect(try days().isEmpty)
        #expect(try suggested() == nil)

        let mixed = addDay("Test Mixed", order: 2, [walk, press])
        #expect(try days().map(\.name) == ["Test Mixed"])
        #expect(try suggested() == .planDay(mixed.id))

        // Also when it is the last workout's day.
        log(walk, on: 1, kg: nil, reps: nil).planDay = cardio
        #expect(try suggested() == .planDay(mixed.id))
    }

    @Test func withoutAPlanOtherIsSuggested() throws {
        let row = makeExercise("Test Row", in: ctx)
        log(row, on: 0)

        #expect(try suggested() == .other)
    }

    private func best(_ id: UUID) throws -> String? {
        try ctx.save()
        return try ProgressReader.bestText(exerciseID: id, in: ctx)
    }

    @Test func bestTextIsTheHeaviestSetOfAFinishedWorkout() throws {
        let press = makeExercise("Test Press", in: ctx)
        log(press, on: 0, kg: 24, reps: 10)
        log(press, on: 1, kg: 22.5, reps: 12)
        log(press, on: 2, kg: 40, reps: 10, finished: false)
        log(press, on: 3, kg: 50, reps: 10, type: .warmup)

        #expect(try best(press.id) == "24 kg × 10")
    }

    @Test func bestTextWithoutWeightIsTheMostRepsInOneWorkout() throws {
        let pullUp = makeExercise("Test Pull", in: ctx)
        logWorkout(ctx, exercise: pullUp, startedAt: day(0), sets: [
            (0, nil, .normal, nil, 15), (1, nil, .normal, 0, 9),
        ])
        log(pullUp, on: 1, kg: nil, reps: 18)

        #expect(try best(pullUp.id) == "24 reps")
    }

    @Test func bestTextIsNilWithNothingToShow() throws {
        let press = makeExercise("Test Press", in: ctx)
        let walk = makeExercise("Test Walk", muscles: ["cardio"], in: ctx)
        log(walk, on: 0)

        #expect(try best(press.id) == nil, "never logged")
        log(press, on: 1, finished: false)
        #expect(try best(press.id) == nil, "only in an unfinished workout")
        #expect(try best(walk.id) == nil, "cardio")
        #expect(try best(UUID()) == nil, "no such exercise")
    }

    @Test func readsAStoreFileOnDisk() throws {
        try withTemporaryStore { url in
            let writer = ModelContext(try WorkoutStore.makeContainer(url: url))
            let press = makeExercise("Test Press", in: writer)
            let row = makeExercise("Test Row", in: writer)
            let warmedUp = makeExercise("Test Curl", in: writer)
            let planDay = addDay("Test A", order: 0, [press], in: writer)
            logWorkout(writer, exercise: row, startedAt: day(0), sets: [(0, nil, .normal, 40, 10)])
            logWorkout(writer, exercise: warmedUp, startedAt: day(0), sets: [(0, nil, .warmup, 5, 10)])
            logWorkout(writer, exercise: press, startedAt: day(1), sets: [(0, nil, .normal, 50, 10)]).planDay = planDay
            try writer.save()

            let reader = ModelContext(try WorkoutStore.makeContainer(url: url))

            #expect(try ProgressReader.days(in: reader).map(\.id) == [.planDay(planDay.id), .other])
            #expect(try ProgressReader.suggestedDay(in: reader) == .planDay(planDay.id))
            #expect(try ProgressReader.overview(now: day(2), in: reader).hasExercises)
            #expect(try ProgressReader.rows(for: .planDay(planDay.id), in: reader).map(\.best) == ["50 kg × 10"])
            #expect(try ProgressReader.rows(for: .other, in: reader).map(\.name) == ["Test Row"])
        }
    }
}
