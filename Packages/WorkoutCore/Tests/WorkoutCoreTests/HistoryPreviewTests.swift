import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

/// Previewing and applying history files: what would be added, what is already there, what is skipped and why.
@MainActor
struct HistoryPreviewTests {
    /// Fixed calendar so dates and noon starts don't depend on the machine running the tests.
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return calendar
    }

    /// Two workouts with invented numbers: a Pull day and a short walk.
    private let twoWorkouts = #"""
    {"version":1,"workouts":[
      {"date":"2026-03-02","title":"Test Pull","planDay":null,"durationMin":50,"source":"movemate","sets":[
        {"exercise":"Lat Pulldown","setIndex":0,"weightKg":11,"reps":7},
        {"exercise":"Seated Row","setIndex":0,"weightKg":22,"reps":6},
        {"exercise":"Lat Pulldown","setIndex":1,"weightKg":10,"reps":8}]},
      {"date":"2026-03-04","title":"Test Walk","planDay":null,"durationMin":20,"source":"dashboard","sets":[
        {"exercise":"Treadmill Walk","setIndex":0,"durationMin":12.5,"speedKmh":4.5,"inclineLevel":6}]}]}
    """#

    private func read(_ json: String) throws -> (HistoryFile, ImportSource) {
        (try HistoryFile.decode(from: Data(json.utf8)), ImportSource(json: json, lineOffset: 0))
    }

    private func preview(_ json: String, in ctx: ModelContext) throws -> HistoryImportPreview {
        let (file, source) = try read(json)
        return try HistoryImporter.preview(file, source: source, context: ctx, calendar: calendar)
    }

    private func apply(_ json: String, in ctx: ModelContext) throws -> ImportReceipt {
        let (file, source) = try read(json)
        return try HistoryImporter.apply(file, source: source, context: ctx, calendar: calendar)
    }

    @Test func previewListsAddAndAlready() throws {
        let ctx = try makeContext()
        _ = try apply(twoWorkouts, in: ctx)

        let more = #"""
        {"version":1,"workouts":[
          {"date":"2026-03-02","title":"Test Pull","planDay":null,"durationMin":50,"source":"movemate","sets":[
            {"exercise":"Lat Pulldown","setIndex":0,"weightKg":11,"reps":7}]},
          {"date":"2026-03-06","title":"Test Legs","planDay":null,"durationMin":45,"source":"mystery","sets":[
            {"exercise":"Leg Press","setIndex":0,"weightKg":60,"reps":10},
            {"exercise":"Leg Press","setIndex":1,"weightKg":60,"reps":9}]}]}
        """#
        let result = try preview(more, in: ctx)
        #expect(result.alreadyImported == [.init(date: "2026-03-02", title: "Test Pull", setCount: 1, source: "movemate")])
        #expect(result.willAdd == [.init(date: "2026-03-06", title: "Test Legs", setCount: 2, source: "museImport")])
        #expect(result.skipped.isEmpty)
        #expect(result.hasChanges)
    }

    @Test func looseTitleDuplicate() throws {
        let ctx = try makeContext()
        let stored = #"""
        {"version":1,"workouts":[{"date":"2026-03-05","title":"Day 4 – Shoulders + Arms","planDay":null,"durationMin":40,"source":"movemate","sets":[]}]}
        """#
        _ = try apply(stored, in: ctx)
        let retyped = #"""
        {"version":1,"workouts":[{"date":"2026-03-05","title":"Day 4 - Shoulders  + arms","planDay":null,"durationMin":40,"source":"museImport","sets":[]}]}
        """#
        let result = try preview(retyped, in: ctx)
        #expect(result.willAdd.isEmpty)
        #expect(result.alreadyImported.map(\.title) == ["Day 4 - Shoulders  + arms"])
        #expect(!result.hasChanges)
        #expect(try apply(retyped, in: ctx).workoutIDs.isEmpty)
        #expect(try ctx.fetchCount(FetchDescriptor<Workout>()) == 1)
    }

    @Test func inFileDuplicateListed() throws {
        let json = #"""
        {"version":1,"workouts":[
          {"date":"2026-03-02","title":"Pull","planDay":null,"durationMin":50,"source":"movemate","sets":[
            {"exercise":"Lat Pulldown","setIndex":0,"weightKg":11,"reps":7}]},
          {"date":"2026-03-02","title":"pull","planDay":null,"durationMin":50,"source":"movemate","sets":[
            {"exercise":"Lat Pulldown","setIndex":0,"weightKg":99,"reps":1}]}]}
        """#
        let ctx = try makeContext()
        let result = try preview(json, in: ctx)
        #expect(result.willAdd.count == 1)
        #expect(result.skipped == ["pull on 2026-03-02 appears twice in this file"])

        let receipt = try apply(json, in: ctx)
        #expect(receipt.workoutIDs.count == 1)
        // The first copy is the one that lands.
        let sets = try ctx.fetch(FetchDescriptor<WorkoutSet>())
        #expect(sets.map(\.weightKg) == [11])
    }

    @Test func newExercisesListed() throws {
        let ctx = try makeContext()
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        let json = #"""
        {"version":1,"workouts":[{"date":"2026-03-02","title":"T","planDay":null,"durationMin":40,"source":"movemate","sets":[
          {"exercise":"lat pulldown","setIndex":0,"weightKg":11,"reps":7},
          {"exercise":" Zercher Squat ","setIndex":0,"weightKg":30,"reps":5},
          {"exercise":"zercher squat","setIndex":1,"weightKg":30,"reps":5},
          {"exercise":"Sled Zigzag Raise","setIndex":0,"weightKg":5,"reps":12}]}]}
        """#
        let result = try preview(json, in: ctx)
        #expect(result.newExercises == ["Zercher Squat", "Sled Zigzag Raise"])
    }

    @Test func exercisesOfSkippedWorkoutsAreNotListedAsNew() throws {
        let ctx = try makeContext()
        _ = try apply(twoWorkouts, in: ctx)
        let result = try preview(twoWorkouts, in: ctx)
        #expect(result.newExercises.isEmpty)
    }

    @Test func sameDayNoteForAppWorkout() throws {
        let ctx = try makeContext()
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 2, hour: 18)))
        let appWorkout = Workout(planDay: nil, title: "Evening Run", startedAt: start, finishedAt: start, source: .app)
        ctx.insert(appWorkout)
        try ctx.save()

        let json = #"""
        {"version":1,"workouts":[{"date":"2026-03-02","title":"Pull","planDay":null,"durationMin":50,"source":"movemate","sets":[]}]}
        """#
        let result = try preview(json, in: ctx)
        #expect(result.sameDayNotes == ["You also logged Evening Run on 2 Mar in the app"])
        #expect(result.willAdd.count == 1)

        let receipt = try apply(json, in: ctx)
        #expect(receipt.workoutIDs.count == 1)
        #expect(try ctx.fetchCount(FetchDescriptor<Workout>()) == 2)
    }

    @Test func sameTitleDifferentTimeGetsNote() throws {
        let ctx = try makeContext()
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 2, hour: 18)))
        ctx.insert(Workout(planDay: nil, title: "Pull", startedAt: start, finishedAt: start, source: .app))
        try ctx.save()

        let json = #"""
        {"version":1,"workouts":[{"date":"2026-03-02","title":"pull","planDay":null,"durationMin":50,"source":"movemate","sets":[]}]}
        """#
        let result = try preview(json, in: ctx)
        #expect(result.sameDayNotes == ["You also logged Pull on 2 Mar in the app"])
        #expect(result.willAdd.count == 1)
        #expect(result.alreadyImported.isEmpty)
        #expect(try apply(json, in: ctx).workoutIDs.count == 1)
        #expect(try ctx.fetchCount(FetchDescriptor<Workout>()) == 2)
    }

    @Test(arguments: [WorkoutSource.museImport, .movemate, .dashboard])
    func sameDayNoteForImportedWorkout(source: WorkoutSource) throws {
        let ctx = try makeContext()
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 2, hour: 12)))
        ctx.insert(Workout(planDay: nil, title: "Evening Run", startedAt: start, finishedAt: start, source: source))
        try ctx.save()

        let json = #"""
        {"version":1,"workouts":[{"date":"2026-03-02","title":"Pull","planDay":null,"durationMin":50,"source":"movemate","sets":[]}]}
        """#
        #expect(try preview(json, in: ctx).sameDayNotes == ["You already have Evening Run on 2 Mar"])
    }

    @Test func noSameDayNoteForOtherDays() throws {
        let ctx = try makeContext()
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 3, hour: 18)))
        ctx.insert(Workout(planDay: nil, title: "Evening Run", startedAt: start, finishedAt: start, source: .app))
        try ctx.save()
        let json = #"""
        {"version":1,"workouts":[{"date":"2026-03-02","title":"Pull","planDay":null,"durationMin":50,"source":"movemate","sets":[]}]}
        """#
        #expect(try preview(json, in: ctx).sameDayNotes.isEmpty)
    }

    @Test func receiptHasIDs() throws {
        let ctx = try makeContext()
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        let exercisesBefore = Set(try ctx.fetch(FetchDescriptor<Exercise>()).map(\.id))

        let receipt = try apply(twoWorkouts, in: ctx)
        let workouts = try ctx.fetch(FetchDescriptor<Workout>())
        #expect(Set(receipt.workoutIDs) == Set(workouts.map(\.id)))
        #expect(receipt.workoutIDs.count == 2)

        let created = try ctx.fetch(FetchDescriptor<Exercise>()).filter { !exercisesBefore.contains($0.id) }
        #expect(Set(receipt.createdExerciseIDs) == Set(created.map(\.id)))
        #expect(!created.isEmpty)
        #expect(receipt.summary == "2 workouts added, \(created.count) new exercise\(created.count == 1 ? "" : "s")")
    }

    @Test func summaryForOneWorkoutAndNoNewExercises() throws {
        let ctx = try makeContext()
        let json = #"""
        {"version":1,"workouts":[{"date":"2026-03-02","title":"Pull","planDay":null,"durationMin":50,"source":"movemate","sets":[]}]}
        """#
        #expect(try apply(json, in: ctx).summary == "1 workout added")
        #expect(try apply(json, in: ctx).summary == "No new workouts")
    }

    @Test func secondApplyAddsNothing() throws {
        let ctx = try makeContext()
        _ = try apply(twoWorkouts, in: ctx)
        let second = try apply(twoWorkouts, in: ctx)
        #expect(second.workoutIDs.isEmpty)
        #expect(second.createdExerciseIDs.isEmpty)
        #expect(try ctx.fetchCount(FetchDescriptor<Workout>()) == 2)
        #expect(try ctx.fetchCount(FetchDescriptor<WorkoutSet>()) == 4)
    }

    @Test func previewSavesNothing() throws {
        let ctx = try makeContext()
        let result = try preview(twoWorkouts, in: ctx)
        #expect(result.willAdd.count == 2)
        #expect(!ctx.hasChanges)
        #expect(try ctx.fetchCount(FetchDescriptor<Workout>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<Exercise>()) == 0)
    }

    @Test func badDateIsReportedWithLine() throws {
        let json = """
        {"version":1,"workouts":[
          {"date":"18/12/2026","title":"T","planDay":null,"durationMin":40,"source":"movemate","sets":[]}]}
        """
        let ctx = try makeContext()
        let (file, source) = try read(json)
        let expected = ImportError(
            field: "workouts[0].date", line: 2, reason: "expected yyyy-MM-dd",
            column: 4, near: #"  {"date":"18/12/2026",…"#)
        #expect(throws: expected) {
            try HistoryImporter.preview(file, source: source, context: ctx, calendar: calendar)
        }
        #expect(throws: expected) {
            try HistoryImporter.apply(file, source: source, context: ctx, calendar: calendar)
        }
        #expect(try ctx.fetchCount(FetchDescriptor<Workout>()) == 0)
    }

    @Test func emptyExerciseNameIsReported() throws {
        let json = """
        {"version":1,"workouts":[
          {"date":"2026-03-02","title":"T","planDay":null,"durationMin":40,"source":"movemate","sets":[
            {"exercise":"  ","setIndex":0,"weightKg":11,"reps":7}]}]}
        """
        let ctx = try makeContext()
        let (file, source) = try read(json)
        let expected = ImportError(
            field: "workouts[0].sets[0].exercise", line: 3, reason: "name is empty",
            column: 6, near: #"    {"exercise":"  ","set…"#)
        #expect(throws: expected) {
            try HistoryImporter.preview(file, source: source, context: ctx, calendar: calendar)
        }
    }

    @Test func looseTitleNormalises() {
        #expect(NameKey.looseTitle("  Day 4 –  Shoulders\t+ Arms ") == "day 4 - shoulders + arms")
        #expect(NameKey.looseTitle("A — B") == NameKey.looseTitle("a - b"))
    }
}
