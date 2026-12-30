import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

/// Adds an exercise slot with completed sets `(setIndex, side, type)` to `workout`, after the slots it has.
@MainActor
@discardableResult
func addSlot(
    _ ctx: ModelContext, _ exercise: Exercise, to workout: Workout, sets: [(Int, Side?, SetType)],
    tickedAt: Date? = nil
) -> WorkoutExercise {
    let item = WorkoutExercise(
        exercise: exercise, sortOrder: workout.exercises.count, targetSets: sets.count,
        repRangeLow: nil, repRangeHigh: nil, restSeconds: 90, notes: ""
    )
    ctx.insert(item)
    item.workout = workout
    for (order, spec) in sets.enumerated() {
        let set = WorkoutSet(
            exercise: exercise, setIndex: spec.0, setType: spec.2,
            weightKg: 20, reps: 10, side: spec.1, completedAt: tickedAt ?? workout.startedAt
        )
        set.rowOrder = order
        ctx.insert(set)
        set.workout = workout
        set.workoutExercise = item
    }
    return item
}

/// A finished workout with no exercises yet.
@MainActor
func emptyWorkout(_ ctx: ModelContext, at startedAt: Date, finished: Bool = true) -> Workout {
    let workout = Workout(
        planDay: nil, title: "Made-up day", startedAt: startedAt,
        finishedAt: finished ? startedAt.addingTimeInterval(3600) : nil, durationMinutes: 60, source: .app
    )
    ctx.insert(workout)
    return workout
}

/// `count` normal sets, numbered from 0.
func normalSets(_ count: Int) -> [(Int, Side?, SetType)] {
    (0..<count).map { ($0, nil, .normal) }
}

/// The exercises here are made up, so their parts come from the stored muscle names.
@MainActor
struct MuscleSetsTests {
    let ctx: ModelContext
    let calendar: Calendar
    /// Wednesday 17 June 2026, 12:00 in Kolkata. Its week starts on Monday the 15th.
    let now: Date

    init() throws {
        ctx = try makeContext()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Kolkata"))
        calendar.firstWeekday = 1 // A region that starts its week on Sunday.
        self.calendar = calendar
        now = try #require(calendar.date(from: DateComponents(year: 2026, month: 6, day: 17, hour: 12)))
    }

    private func june(_ day: Int, _ hour: Int = 12, _ minute: Int = 0) throws -> Date {
        try #require(calendar.date(from: DateComponents(
            year: 2026, month: 6, day: day, hour: hour, minute: minute
        )))
    }

    private func exercise(_ muscles: String...) -> Exercise {
        makeExercise("Made-up \(muscles.joined(separator: " "))", muscles: muscles, in: ctx)
    }

    @discardableResult
    private func log(
        _ exercise: Exercise, _ sets: [(Int, Side?, SetType)], at date: Date? = nil, finished: Bool = true
    ) -> Workout {
        let workout = emptyWorkout(ctx, at: date ?? now, finished: finished)
        addSlot(ctx, exercise, to: workout, sets: sets)
        return workout
    }

    private func count(
        _ workouts: [Workout], _ range: MuscleSets.Range = .thisWeek, days: [PlanDay] = []
    ) -> MuscleSets {
        MuscleSets(range: range, workouts: workouts, days: days, now: now, targets: .empty, calendar: calendar)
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

    private func sets(_ result: MuscleSets, _ muscle: Muscle) -> Double? {
        result.rows.first { $0.muscle == muscle }?.sets
    }

    @Test func theIntervalRunsFromAMondayToTheNextOne() throws {
        let week = MuscleSets.interval(.thisWeek, now: now, calendar: calendar)
        let fourWeeks = MuscleSets.interval(.fourWeeks, now: now, calendar: calendar)
        let may25 = try #require(calendar.date(from: DateComponents(year: 2026, month: 5, day: 25)))

        #expect(week.start == (try june(15, 0)))
        #expect(week.end == (try june(22, 0)))
        #expect(fourWeeks.start == may25)
        #expect(fourWeeks.end == week.end)
    }

    @Test func aSetForSeveralPartsCountsOnceForTheMuscle() {
        let result = count([log(exercise("chest"), normalSets(3))])

        #expect(result.rows.map(\.muscle) == [.chest])
        #expect(sets(result, .chest) == 3)
        #expect(result.perPart == [.upperChest: 3, .lowerChest: 3])
        #expect(result.rows[0].parts.isEmpty)
    }

    @Test func standingAndSeatedCalfRaisesListTheirParts() {
        let workout = emptyWorkout(ctx, at: now)
        addSlot(ctx, exercise("gastrocnemius"), to: workout, sets: normalSets(4))
        addSlot(ctx, exercise("soleus"), to: workout, sets: normalSets(4))

        let result = count([workout])

        #expect(sets(result, .calves) == 8)
        #expect(result.perPart == [.upperCalf: 4, .lowerCalf: 4])
        #expect(result.perPart.values.map(MuscleSets.step) == [1, 1])
        #expect(result.rows[0].parts == [
            MuscleSets.Row.Part(part: .upperCalf, sets: 4), MuscleSets.Row.Part(part: .lowerCalf, sets: 4),
        ])
    }

    @Test func onePartAloneIsNotListed() {
        let result = count([log(exercise("upper chest"), normalSets(4))])

        #expect(result.rows[0].parts.isEmpty)
    }

    @Test func leftAndRightAreOneSet() {
        let both = log(exercise("lats"), [
            (0, .right, .normal), (0, .left, .normal), (1, .right, .normal), (1, .left, .normal),
        ])
        let oneSide = log(exercise("biceps"), [(0, .left, .normal), (1, .right, .normal)])

        let result = count([both, oneSide])

        #expect(sets(result, .lats) == 2)
        #expect(sets(result, .biceps) == 2)
    }

    @Test func theSameExerciseInTwoSlotsCountsBoth() {
        let lats = exercise("lats")
        let workout = emptyWorkout(ctx, at: now)
        addSlot(ctx, lats, to: workout, sets: normalSets(2))
        addSlot(ctx, lats, to: workout, sets: normalSets(2))

        #expect(sets(count([workout]), .lats) == 4)
    }

    @Test func warmUpsUntickedAndUnfinishedDoNotCount() {
        let warmup = log(exercise("lats"), [(0, nil, .warmup), (0, nil, .normal), (1, nil, .drop)])
        let unticked = log(exercise("biceps"), normalSets(1))
        unticked.sets[0].completedAt = nil
        let unfinished = log(exercise("quads"), normalSets(1), finished: false)

        let result = count([warmup, unticked, unfinished])

        #expect(result.rows.map(\.muscle) == [.lats])
        #expect(sets(result, .lats) == 2)
    }

    @Test func cardioAndDeletedExercisesCountForNothing() throws {
        let walk = log(exercise("cardio", "calves"), normalSets(1))
        let gone = exercise("lats")
        let workout = log(gone, normalSets(2))
        try ctx.save()
        ctx.delete(gone)

        #expect(count([walk, workout]).rows.isEmpty)
        try ctx.save()
        #expect(count([walk, workout]).rows.isEmpty)
    }

    @Test func twoWorkoutsOnOneDayBothCount() {
        let lats = exercise("lats")

        let result = count([log(lats, normalSets(3)), log(lats, normalSets(3))])

        #expect(sets(result, .lats) == 6)
    }

    @Test func theWeekRunsFromMondayToSundayNight() throws {
        let lats = exercise("lats")
        let workouts = [
            log(lats, normalSets(1), at: try june(14, 23, 59)), // Sunday before
            log(lats, normalSets(2), at: try june(15, 0, 0)),
            log(lats, normalSets(4), at: try june(21, 23, 59)), // Sunday night
            log(lats, normalSets(8), at: try june(22, 0, 0)),
        ]

        #expect(sets(count(workouts), .lats) == 6)
    }

    @Test func fourWeeksIsTheAverageOfThisWeekAndTheThreeBefore() throws {
        let lats = exercise("lats")
        let may25 = try #require(calendar.date(from: DateComponents(year: 2026, month: 5, day: 25)))
        let workouts = [
            log(lats, normalSets(16), at: may25.addingTimeInterval(-60)), // the fifth week back
            log(lats, normalSets(3), at: may25),
            // The week of 1 June is empty.
            log(lats, normalSets(2), at: try june(9)),
            log(lats, normalSets(4), at: now),
        ]

        let result = count(workouts, .fourWeeks)

        #expect(sets(result, .lats) == 2.25)
        #expect(result.perPart == [.lats: 2.25])
    }

    @Test func mostSetsFirstAndTiesInTheMusclesOrder() {
        let workout = emptyWorkout(ctx, at: now)
        addSlot(ctx, exercise("calves"), to: workout, sets: normalSets(2))
        addSlot(ctx, exercise("quads"), to: workout, sets: normalSets(3))
        addSlot(ctx, exercise("lats"), to: workout, sets: normalSets(2))

        #expect(count([workout]).rows.map(\.muscle) == [.quads, .lats, .calves])
    }

    @Test func notTrainedListsOnlyThePlansMuscles() {
        let lats = exercise("lats")
        let day = planDay([lats, exercise("calves"), exercise("chest"), exercise("cardio")])
        let workout = emptyWorkout(ctx, at: now)
        addSlot(ctx, lats, to: workout, sets: normalSets(1))
        addSlot(ctx, exercise("biceps"), to: workout, sets: normalSets(1))

        #expect(count([workout], days: [day]).notTrained == [.chest, .calves])
        #expect(count([], days: []).notTrained.isEmpty)
    }

    @Test(arguments: [
        (0.0, 0), (0.25, 1), (1, 1), (4, 1), (4.5, 2), (5, 2), (7, 2), (7.5, 3), (8, 3),
    ])
    func theStepOfANumberOfSets(sets: Double, step: Int) {
        #expect(MuscleSets.step(sets) == step)
    }

    @Test func everyPartHasAShortName() {
        #expect(Muscle.calves.parts.map(\.shortName) == ["upper", "lower"])
        #expect(Muscle.triceps.parts.map(\.shortName) == ["long head", "the rest"])
        #expect(Muscle.quads.parts.map(\.shortName) == ["outer", "inner", "middle"])
        #expect(Muscle.glutes.parts.map(\.shortName) == ["main", "upper", "side"])
        #expect(BodyPart.lats.shortName == "lats")
    }
}
