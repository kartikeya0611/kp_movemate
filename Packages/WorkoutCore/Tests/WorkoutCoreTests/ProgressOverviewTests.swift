import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct ProgressOverviewTests {
    let ctx: ModelContext
    let press: Exercise
    let calendar: Calendar
    /// Wednesday 17 June 2026, 12:00 in Kolkata.
    let now: Date

    init() throws {
        ctx = try makeContext()
        press = makeExercise("Test Press", in: ctx)
        calendar = try Self.calendar("Asia/Kolkata")
        now = try #require(calendar.date(from: DateComponents(year: 2026, month: 6, day: 17, hour: 12)))
    }

    private static func calendar(_ zone: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        return calendar
    }

    private func daysAgo(_ days: Int) -> Date {
        now.addingTimeInterval(Double(-days) * 86_400)
    }

    private func date(
        _ calendar: Calendar, _ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0
    ) throws -> Date {
        try #require(calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour, minute: minute
        )))
    }

    /// One finished workout with normal sets `(kg, reps)`.
    @discardableResult
    private func log(_ exercise: Exercise, _ startedAt: Date, _ sets: [(Double?, Int?)]) -> Workout {
        logWorkout(ctx, exercise: exercise, startedAt: startedAt, sets: sets.enumerated().map {
            ($0.offset, nil, .normal, $0.element.0, $0.element.1)
        })
    }

    /// Adds a second exercise slot to `workout`, after the ones it has.
    private func add(_ exercise: Exercise, to workout: Workout, type: SetType = .normal, kg: Double?, reps: Int?) {
        let item = WorkoutExercise(
            exercise: exercise, sortOrder: workout.exercises.count, targetSets: 1,
            repRangeLow: nil, repRangeHigh: nil, restSeconds: 90, notes: ""
        )
        ctx.insert(item)
        item.workout = workout
        let set = WorkoutSet(
            exercise: exercise, setIndex: 0, setType: type,
            weightKg: kg, reps: reps, completedAt: workout.startedAt
        )
        ctx.insert(set)
        set.workout = workout
        set.workoutExercise = item
    }

    private func read(at date: Date? = nil, calendar: Calendar? = nil) throws -> ProgressOverview {
        try ctx.save()
        return try ProgressReader.overview(now: date ?? now, calendar: calendar ?? self.calendar, in: ctx)
    }

    @Test func anEmptyStoreShowsNothing() throws {
        let overview = try read()
        #expect(overview.lastWorkout == nil)
        #expect(overview.improvements.isEmpty)
        #expect(overview.weeks.map(\.workoutCount) == Array(repeating: 0, count: 8))
        #expect(overview.weeks.last?.start == (try date(calendar, 2026, 6, 15, 0)))
        #expect(overview.weeks.first?.start == (try date(calendar, 2026, 4, 27, 0)))
        #expect(overview.latestWeightKg == nil)
    }

    @Test func theLatestBodyWeightIsShown() throws {
        ctx.insert(BodyMetric(measuredAt: daysAgo(1), weightKg: 81.2))
        ctx.insert(BodyMetric(measuredAt: daysAgo(9), weightKg: 84))
        #expect(try read().latestWeightKg == 81.2)
    }

    @Test func theRecordsOfOneWorkoutAreReadByThemselves() throws {
        log(press, daysAgo(14), [(50, 10)])
        let middle = log(press, daysAgo(7), [(52.5, 10)])
        log(press, daysAgo(1), [(55, 10)])
        try ctx.save()

        let records = try ProgressReader.records(of: middle, in: ctx)

        #expect(records.map(\.gain) == ["+2.5 kg"])
        #expect(records.map(\.result) == ["52.5 kg × 10"])
    }

    @Test func theFirstWorkoutHasNoRecords() throws {
        let other = makeExercise("Test Row", in: ctx)
        let walk = makeExercise("Test Walk", muscles: ["cardio"], in: ctx)
        let workout = log(press, daysAgo(1), [(50, 10)])
        add(other, to: workout, type: .warmup, kg: 20, reps: 10)
        add(walk, to: workout, kg: nil, reps: nil)

        let last = try #require(try read().lastWorkout)

        #expect(last.title == "Test")
        #expect(last.date == daysAgo(1))
        #expect(last.exerciseCount == 2)
        #expect(last.records.isEmpty)
    }

    @Test func theLastWorkoutIsTheLatestFinishedOneUpToNow() throws {
        log(press, daysAgo(3), [(50, 10)])
        log(press, daysAgo(-1), [(90, 10)])
        logWorkout(ctx, exercise: press, startedAt: daysAgo(1), sets: [(0, nil, .normal, 70, 10)], finished: false)

        #expect(try read().lastWorkout?.date == daysAgo(3))
    }

    @Test(arguments: [
        (50.0, 10, 52.5, 10, "52.5 kg × 10", "+2.5 kg"),
        (50.0, 10, 50.0, 12, "50 kg × 12", "+2 reps"),
        (50.0, 10, 50.0, 11, "50 kg × 11", "+1 rep"),
        (50.0, 12, 52.5, 6, "52.5 kg × 6", "+2.5 kg"),
        (20.4, 10, 22.7, 10, "22.7 kg × 10", "+2.3 kg"),
        (0.0, 8, 0.0, 11, "11 reps", "+3 reps"),
    ])
    func aRecordSaysWhatGotBetter(
        oldKg: Double, oldReps: Int, newKg: Double, newReps: Int, result: String, gain: String
    ) throws {
        log(press, daysAgo(7), [(oldKg, oldReps)])
        log(press, daysAgo(1), [(newKg, newReps)])

        let records = try #require(try read().lastWorkout).records

        let count = try #require(records.first?.count)
        #expect(records == [.init(id: press.id, name: "Test Press", result: result, gain: gain, count: count)])
        #expect(count.text(at: 1) == result)
    }

    @Test func theGainIsOverTheBestBeforeNotTheTimeBefore() throws {
        log(press, daysAgo(20), [(60, 10)])
        log(press, daysAgo(10), [(40, 10)])
        log(press, daysAgo(1), [(62.5, 10)])

        let records = try read().lastWorkout?.records
        #expect(records?.map(\.gain) == ["+2.5 kg"])
        #expect(records?.map { $0.count?.text(at: 1) } == records?.map(\.result))
    }

    @Test func theFirstTimeWithWeightIsARecordOverNone() throws {
        log(press, daysAgo(7), [(nil, 12)])
        log(press, daysAgo(1), [(10, 5)])

        #expect(try read().lastWorkout?.records.map(\.gain) == ["+10 kg"])
    }

    @Test func recordsAreInWorkoutOrderAndOnlyForWhatGotBetter() throws {
        let row = makeExercise("Test Row", in: ctx)
        let curl = makeExercise("Test Curl", in: ctx)
        let first = log(row, daysAgo(7), [(40, 10)])
        add(curl, to: first, kg: 10, reps: 10)
        add(press, to: first, kg: 50, reps: 10)
        let second = log(press, daysAgo(1), [(55, 10)])
        add(curl, to: second, kg: 10, reps: 10)
        add(row, to: second, kg: 45, reps: 10)

        let last = try #require(try read().lastWorkout)

        #expect(last.records.map(\.name) == ["Test Press", "Test Row"])
        #expect(last.exerciseCount == 3)
    }

    @Test(arguments: [[5, 10], [35, 45]])
    func oneWindowAloneIsNoImprovement(days: [Int]) throws {
        log(press, daysAgo(days[0]), [(60, 10)])
        log(press, daysAgo(days[1]), [(50, 10)])

        #expect(try read().improvements.isEmpty)
    }

    @Test(arguments: [(50.0, 10), (45.0, 15)])
    func noBetterIsNoImprovement(kg: Double, reps: Int) throws {
        log(press, daysAgo(40), [(50, 10)])
        log(press, daysAgo(5), [(kg, reps)])

        #expect(try read().improvements.isEmpty)
    }

    @Test func theThreeBiggestImprovementsComeFirst() throws {
        // Relative gains: 4 %, 20 %, 10 %, and two reps without weight at 25 %.
        let row = makeExercise("Test Row", in: ctx)
        let curl = makeExercise("Test Curl", in: ctx)
        let pull = makeExercise("Test Pull", in: ctx)
        for (exercise, old, new) in [
            (press, (50.0, 10), (52.0, 10)),
            (row, (50.0, 10), (60.0, 10)),
            (curl, (10.0, 10), (11.0, 10)),
            (pull, (0.0, 8), (0.0, 10)),
        ] {
            log(exercise, daysAgo(40), [(old.0, old.1)])
            log(exercise, daysAgo(5), [(new.0, new.1)])
        }

        let improvements = try read().improvements

        #expect(improvements == [
            .init(id: pull.id, name: "Test Pull", gain: "+2 reps"),
            .init(id: row.id, name: "Test Row", gain: "+10 kg"),
            .init(id: curl.id, name: "Test Curl", gain: "+1 kg"),
        ])
    }

    @Test func equalImprovementsAreSortedByName() throws {
        let row = makeExercise("Test Row", in: ctx)
        let curl = makeExercise("Test Curl", in: ctx)
        for exercise in [row, press, curl] {
            log(exercise, daysAgo(40), [(50, 10)])
            log(exercise, daysAgo(5), [(55, 10)])
        }

        #expect(try read().improvements.map(\.name) == ["Test Curl", "Test Press", "Test Row"])
    }

    @Test func eachWindowUsesItsBestSet() throws {
        log(press, daysAgo(50), [(50, 10)])
        log(press, daysAgo(40), [(45, 10)])
        log(press, daysAgo(20), [(57.5, 10)])
        log(press, daysAgo(5), [(40, 10)])

        #expect(try read().improvements.map(\.gain) == ["+7.5 kg"])
    }

    @Test func thirtyDaysAgoIsInTheOlderWindow() throws {
        log(press, daysAgo(30), [(50, 10)])
        #expect(try read().improvements.isEmpty)

        log(press, daysAgo(29), [(55, 10)])
        #expect(try read().improvements.map(\.gain) == ["+5 kg"])
    }

    @Test func thirtyOneDaysAgoIsInTheOlderWindow() throws {
        log(press, daysAgo(31), [(50, 10)])
        log(press, daysAgo(30), [(55, 10)])
        #expect(try read().improvements.isEmpty)
    }

    @Test func setsOlderThanSixtyDaysChangeNothing() throws {
        // With weight long ago, but judged by total reps within the 60 days.
        log(press, daysAgo(60), [(100, 10)])
        log(press, daysAgo(40), [(nil, 8)])
        log(press, daysAgo(5), [(nil, 9)])

        #expect(try read().improvements.map(\.gain) == ["+1 rep"])
    }

    @Test func withWeightTheSetsWithoutItAreLeftOutOfImprovements() throws {
        log(press, daysAgo(40), [(10, 8)])
        log(press, daysAgo(35), [(nil, 30)])
        log(press, daysAgo(5), [(12.5, 8)])

        #expect(try read().improvements.map(\.gain) == ["+2.5 kg"])
    }

    @Test func theFirstWeightAfterNoneIsNothingToCompare() throws {
        log(press, daysAgo(40), [(nil, 12)])
        log(press, daysAgo(5), [(10, 8)])

        #expect(try read().improvements.isEmpty)
    }

    @Test func mondayStartsANewWeek() throws {
        log(press, try date(calendar, 2026, 6, 14, 23, 59), [(50, 10)])
        log(press, try date(calendar, 2026, 6, 15, 0, 0), [(50, 10)])
        log(press, try date(calendar, 2026, 6, 16), [(50, 10)])

        #expect(try read().weeks.suffix(2).map(\.workoutCount) == [1, 2])
    }

    @Test func weeksRunAcrossNewYear() throws {
        let today = try date(calendar, 2027, 1, 6)
        log(press, try date(calendar, 2026, 12, 28), [(50, 10)])
        log(press, try date(calendar, 2027, 1, 3, 23), [(50, 10)])
        log(press, try date(calendar, 2027, 1, 4), [(50, 10)])

        let weeks = try read(at: today).weeks

        #expect(weeks.suffix(2).map(\.start) == [
            try date(calendar, 2026, 12, 28, 0), try date(calendar, 2027, 1, 4, 0),
        ])
        #expect(weeks.map(\.workoutCount) == [0, 0, 0, 0, 0, 0, 2, 1])
    }

    @Test func weeksKeepMondayAcrossAClockChange() throws {
        // London's clocks go back on Sunday 25 October 2026.
        let london = try Self.calendar("Europe/London")
        log(press, try date(london, 2026, 10, 25, 23, 30), [(50, 10)])
        log(press, try date(london, 2026, 10, 26, 0, 30), [(50, 10)])

        let weeks = try read(at: try date(london, 2026, 10, 28), calendar: london).weeks

        #expect(weeks.map(\.start) == [
            try date(london, 2026, 9, 7, 0), try date(london, 2026, 9, 14, 0),
            try date(london, 2026, 9, 21, 0), try date(london, 2026, 9, 28, 0),
            try date(london, 2026, 10, 5, 0), try date(london, 2026, 10, 12, 0),
            try date(london, 2026, 10, 19, 0), try date(london, 2026, 10, 26, 0),
        ])
        #expect(weeks.suffix(2).map(\.workoutCount) == [1, 1])
    }

    @Test func everyFinishedWorkoutCountsInItsWeek() throws {
        let walk = makeExercise("Test Walk", muscles: ["cardio"], in: ctx)
        log(walk, daysAgo(1), [(nil, nil)])
        logWorkout(ctx, exercise: press, startedAt: daysAgo(1), sets: [(0, nil, .normal, 50, 10)], finished: false)

        #expect(try read().weeks.last?.workoutCount == 1)
    }

    @Test func anUndoneImportIsGone() throws {
        let json = #"""
        {"version":1,"workouts":[
          {"date":"2026-06-02","title":"Test Pull","planDay":null,"durationMin":50,"source":"movemate","sets":[
            {"exercise":"Test Press","setIndex":0,"weightKg":40,"reps":10}]},
          {"date":"2026-06-09","title":"Test Legs","planDay":null,"durationMin":40,"source":"movemate","sets":[
            {"exercise":"Test Press","setIndex":0,"weightKg":45,"reps":10}]}]}
        """#
        try ctx.save()
        let file = try HistoryFile.decode(from: Data(json.utf8))
        let receipt = try HistoryImporter.apply(file, source: ImportSource(json: json, lineOffset: 0), context: ctx)
        let defaults = InMemoryDefaults()
        ImportUndo.record(receipt, at: now, defaults: defaults)
        #expect(try read().lastWorkout?.records.map(\.gain) == ["+5 kg"])

        try ImportUndo.undo(context: ctx, defaults: defaults)
        let overview = try read()

        #expect(overview.lastWorkout == nil)
        #expect(overview.weeks.map(\.workoutCount) == Array(repeating: 0, count: 8))
    }

    @Test func readsAStoreFileOnDisk() throws {
        try withTemporaryStore { url in
            let writer = ModelContext(try WorkoutStore.makeContainer(url: url))
            let exercise = makeExercise("Test Press", in: writer)
            logWorkout(writer, exercise: exercise, startedAt: daysAgo(40), sets: [(0, nil, .normal, 50, 10)])
            logWorkout(writer, exercise: exercise, startedAt: daysAgo(1), sets: [(0, nil, .normal, 55, 10)])
            writer.insert(BodyMetric(measuredAt: daysAgo(1), weightKg: 80))
            try writer.save()

            let reader = ModelContext(try WorkoutStore.makeContainer(url: url))
            let overview = try ProgressReader.overview(now: now, calendar: calendar, in: reader)

            #expect(overview.lastWorkout?.records.map(\.gain) == ["+5 kg"])
            #expect(overview.improvements.map(\.gain) == ["+5 kg"])
            #expect(overview.weeks.map(\.workoutCount).reduce(0, +) == 2)
            #expect(overview.latestWeightKg == 80)
        }
    }
}
