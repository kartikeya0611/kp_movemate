import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

/// Done and next on the Plan tab. The week here is Monday 21 to Sunday 27 December 2026.
@MainActor
struct PlanWeekTests {
    let ctx: ModelContext
    let pull: PlanDay
    let push: PlanDay
    let legs: PlanDay

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return calendar
    }

    init() throws {
        ctx = try makeContext()
        pull = PlanDay(name: "Pull", sortOrder: 0, notes: nil)
        push = PlanDay(name: "Push", sortOrder: 1, notes: nil)
        legs = PlanDay(name: "Legs", sortOrder: 2, notes: nil)
        for day in [pull, push, legs] { ctx.insert(day) }
        try ctx.save()
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: hour, minute: minute))!
    }

    private var tuesday: Date { date(2026, 12, 22) }
    private var friday: Date { date(2026, 12, 25) }

    @discardableResult
    private func workout(_ day: PlanDay?, at start: Date, finished: Bool = true) -> Workout {
        let workout = Workout(
            planDay: day, title: day?.name ?? "Ad hoc", startedAt: start,
            finishedAt: finished ? start.addingTimeInterval(3600) : nil, source: .app
        )
        ctx.insert(workout)
        return workout
    }

    /// A finished workout with one ticked set of a lats exercise.
    @discardableResult
    private func latsWorkout(at start: Date, finished: Bool = true) -> Workout {
        let exercise = makeExercise("Made-up Pulldown", muscles: ["lats"], in: ctx)
        return logWorkout(ctx, exercise: exercise, startedAt: start,
                          sets: [(1, nil, .normal, 40, 10)], finished: finished)
    }

    /// Pull, Push and Legs, seen on Friday, unless said otherwise.
    private func week(
        _ workouts: [Workout], days: [PlanDay]? = nil, now: Date? = nil, calendar: Calendar? = nil
    ) -> PlanWeek {
        PlanWeek(days: days ?? [pull, push, legs], workouts: workouts, now: now ?? friday,
                 targets: .empty, calendar: calendar ?? self.calendar)
    }

    private func ids(_ days: PlanDay...) -> Set<PersistentIdentifier> {
        Set(days.map(\.persistentModelID))
    }

    @Test func noHistoryStartsWithTheFirstDay() {
        let week = week([])

        #expect(week.done.isEmpty)
        #expect(week.next === pull)
        #expect(!week.isAllDone)
        #expect(week.trained.isEmpty)
        #expect(week.workoutDates.isEmpty)
    }

    @Test func skippedDaysComeBack() {
        let week = week([workout(pull, at: tuesday), workout(legs, at: date(2026, 12, 24))])

        #expect(week.done == ids(pull, legs))
        #expect(week.next === push)
        #expect(!week.isAllDone)
    }

    @Test func twiceCountsOnce() {
        let week = week([workout(pull, at: tuesday), workout(pull, at: date(2026, 12, 23))])

        #expect(week.done == ids(pull))
        #expect(week.next === push)
    }

    @Test func mondayStartsAgain() {
        let lastWeek = [pull, push, legs].map { workout($0, at: date(2026, 12, 18)) }

        let week = week(lastWeek, now: date(2026, 12, 21, hour: 0, minute: 0))

        #expect(week.done.isEmpty)
        #expect(week.next === pull)
        #expect(!week.isAllDone)
        #expect(week.workoutDates.isEmpty)
    }

    @Test func allDone() {
        let week = week([pull, push, legs].map { workout($0, at: tuesday) })

        #expect(week.next == nil)
        #expect(week.isAllDone)
    }

    @Test func noDays() {
        let week = week([workout(nil, at: tuesday)], days: [])

        #expect(week.next == nil)
        #expect(!week.isAllDone)
    }

    @Test func renamedAndReorderedDaysFollow() throws {
        let workouts = [workout(pull, at: tuesday)]
        pull.name = "Back"
        pull.sortOrder = 2
        push.sortOrder = 0
        legs.sortOrder = 1
        try ctx.save()

        let week = week(workouts, days: PlanImporter.inPlanOrder([pull, push, legs]))

        #expect(week.done == ids(pull))
        #expect(week.next === push)
    }

    /// The editor or Muse removes the day that is next, while the screen still holds it.
    @Test func removedNextDayGivesWay() throws {
        let workouts = [workout(pull, at: tuesday)]
        try ctx.save()
        #expect(week(workouts).next === push)

        try PlanEditor.deleteDay(push, in: ctx)

        #expect(week(workouts).next === legs)
    }

    @Test func dayDeletedButNotYetSavedIsSkipped() {
        ctx.delete(pull)

        #expect(week([]).next === push)
    }

    /// A day that goes keeps nothing done, and the workout still ticks its date.
    @Test func removedDoneDayIsForgotten() throws {
        let workouts = [workout(pull, at: tuesday)]
        try ctx.save()

        try PlanEditor.deleteDay(pull, in: ctx)
        let week = week(workouts)

        #expect(week.done.isEmpty)
        #expect(week.workoutDates == [calendar.startOfDay(for: tuesday)])
    }

    @Test func deletedWorkoutIsSkipped() throws {
        let gone = latsWorkout(at: tuesday)
        gone.planDay = pull
        try ctx.save()
        ctx.delete(gone)

        let unsaved = week([gone])
        try ctx.save()
        let saved = week([gone])

        for week in [unsaved, saved] {
            #expect(week.done.isEmpty)
            #expect(week.workoutDates.isEmpty)
            #expect(week.trained.isEmpty)
        }
    }

    @Test func daysWithTheSameNameAreSeparate() throws {
        push.name = "Pull"
        try ctx.save()

        let week = week([workout(pull, at: tuesday)])

        #expect(week.done == ids(pull))
        #expect(week.next === push)
    }

    @Test func workoutWithoutADayTicksItsDateAndTrainsMuscles() {
        let week = week([latsWorkout(at: tuesday)])

        #expect(week.done.isEmpty)
        #expect(week.next === pull)
        #expect(week.workoutDates == [calendar.startOfDay(for: tuesday)])
        #expect(week.trained == [.lats])
    }

    /// Started on Sunday at 23:30 and finished at 0:30 on Monday.
    @Test func sundayNightBelongsToSunday() {
        let sundayLate = date(2026, 12, 27, hour: 23, minute: 30)
        let workouts = [latsWorkout(at: sundayLate)]
        workouts[0].planDay = pull

        let thisWeek = week(workouts)
        let nextWeek = week(workouts, now: date(2026, 12, 28))

        #expect(thisWeek.done == ids(pull))
        #expect(thisWeek.workoutDates == [calendar.startOfDay(for: sundayLate)])
        #expect(thisWeek.trained == [.lats])
        #expect(nextWeek.done.isEmpty)
        #expect(nextWeek.workoutDates.isEmpty)
        #expect(nextWeek.trained.isEmpty)
    }

    @Test func unfinishedCountsForNothing() {
        let unfinished = latsWorkout(at: tuesday, finished: false)
        unfinished.planDay = pull

        let week = week([unfinished])

        #expect(week.done.isEmpty)
        #expect(week.next === pull)
        #expect(week.workoutDates.isEmpty)
        #expect(week.trained.isEmpty)
    }

    @Test func sundayFirstRegionStillStartsOnMonday() {
        var sundayFirst = calendar
        sundayFirst.firstWeekday = 1
        let sunday = date(2026, 12, 27)
        let workouts = [workout(pull, at: sunday), workout(push, at: date(2026, 12, 20))]

        let week = week(workouts, calendar: sundayFirst)

        #expect(week.done == ids(pull))
        #expect(week.workoutDates == [calendar.startOfDay(for: sunday)])
    }

    // MARK: - What a workout added

    /// A finished workout with one ticked set for each of `muscles`.
    private func workout(training muscles: [String], at start: Date) -> Workout {
        let workout = workout(nil, at: start)
        for (index, muscle) in muscles.enumerated() {
            let set = WorkoutSet(
                exercise: makeExercise("Made-up \(muscle)", muscles: [muscle], in: ctx), setIndex: index, weightKg: 40,
                reps: 10, completedAt: start)
            ctx.insert(set)
            set.workout = workout
        }
        return workout
    }

    private func added(_ new: [Workout], to old: [Workout] = [], now: Date? = nil) -> Set<BodyPart>? {
        rises(new, to: old, now: now).map { Set($0.keys) }
    }

    private func rises(
        _ new: [Workout], to old: [Workout] = [], now: Date? = nil
    ) -> [BodyPart: PlanWeek.Rise]? {
        PlanWeek.added(by: Set(new.map(\.id)), in: old + new, now: now ?? friday, targets: .empty, calendar: calendar)
    }

    @Test func aWorkoutAddsWhatNoOtherOneThisWeekTrained() {
        let old = workout(training: ["lats"], at: tuesday)
        let new = workout(training: ["lats", "calves"], at: friday)

        #expect(added([new], to: [old]) == [.upperCalf, .lowerCalf])
        #expect(added([new]) == [.lats, .upperCalf, .lowerCalf])
    }

    /// Nothing new is not the same as no workout: the next day still changes.
    @Test func aWorkoutCanAddNothing() {
        let old = workout(training: ["lats"], at: tuesday)
        #expect(added([workout(training: ["lats"], at: friday)], to: [old]) == [])
        #expect(added([workout(nil, at: friday)], to: [old]) == [])
    }

    @Test func moreSetsInAWeekAreAStrongerStep() {
        let first = workout(training: Array(repeating: "lats", count: 4) + ["calves"], at: tuesday)
        let second = workout(training: ["lats"], at: friday)
        let third = workout(training: Array(repeating: "lats", count: 3), at: friday)

        #expect(week([first]).steps == [.lats: 1, .upperCalf: 1, .lowerCalf: 1])
        #expect(week([first, second]).steps[.lats] == 2)
        #expect(week([first, second, third]).steps[.lats] == 3)
    }

    /// Already trained parts are there only when their colour changes, with the one they had.
    @Test func aWorkoutTakesTrainedPartsToAHigherStep() {
        let old = workout(training: Array(repeating: "lats", count: 4), at: tuesday)
        let one = workout(training: ["lats", "calves"], at: friday)
        #expect(rises([one], to: [old]) == [
            .lats: .init(from: 1, to: 2), .upperCalf: .init(from: 0, to: 1), .lowerCalf: .init(from: 0, to: 1),
        ])

        let many = workout(training: Array(repeating: "lats", count: 8), at: friday)
        #expect(rises([many]) == [.lats: .init(from: 0, to: 3)])
        #expect(rises([one], to: [many]) == [.upperCalf: .init(from: 0, to: 1), .lowerCalf: .init(from: 0, to: 1)])
    }

    @Test func twoWorkoutsAddWhatEitherTrained() {
        let old = workout(training: ["chest"], at: tuesday)
        let first = workout(training: ["chest", "lats"], at: date(2026, 12, 24))
        let second = workout(training: ["lats", "calves"], at: friday)

        #expect(added([first, second], to: [old]) == [.lats, .upperCalf, .lowerCalf])
    }

    @Test func aWorkoutOfAnotherWeekIsNotThere() {
        let sunday = workout(training: ["lats"], at: date(2026, 12, 20, hour: 23, minute: 30))
        let old = workout(training: ["chest"], at: tuesday)
        #expect(added([sunday], to: [old]) == nil)
        #expect(added([old], now: date(2026, 12, 28, hour: 0)) == nil)
    }

    /// What was trained before counts, whatever happened to the workout since.
    @Test func aDeletedOrEditedWorkoutAddsOnlyWhatIsLeft() throws {
        let gone = workout(training: ["chest"], at: tuesday)
        let edited = workout(training: ["lats", "calves"], at: friday)
        try ctx.save()
        let id = gone.id
        ctx.delete(gone)
        for set in edited.sets where set.exercise?.name == "Made-up calves" { set.completedAt = nil }
        try ctx.save()

        #expect(added([edited]) == [.lats])
        #expect(PlanWeek.added(by: [id], in: [gone, edited], now: friday, targets: .empty, calendar: calendar) == nil)
        #expect(PlanWeek.added(by: [], in: [edited], now: friday, targets: .empty, calendar: calendar) == nil)
    }
}
