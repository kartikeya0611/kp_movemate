import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

/// The real history file, read in place when it exists (it is personal and git-ignored).
private let realHistoryURL: URL = {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { url.deleteLastPathComponent() }
    return url.appending(path: "data/seed/history.json")
}()

@MainActor
struct HistoryImporterTests {
    /// Two workouts with invented numbers: a Pull day with 3 strength sets and an ad hoc cardio session.
    private let twoWorkouts = #"""
    {"version":1,"workouts":[
      {"date":"2026-03-02","title":"Test Pull","planDay":"Pull","durationMin":50,"source":"movemate","sets":[
        {"exercise":"Lat Pulldown","setIndex":0,"weightKg":11,"reps":7},
        {"exercise":"Seated Row","setIndex":0,"weightKg":22,"reps":6},
        {"exercise":"Lat Pulldown","setIndex":1,"weightKg":10,"reps":8}]},
      {"date":"2026-03-04","title":"Test Walk","planDay":null,"durationMin":20,"source":"movemate","sets":[
        {"exercise":"Treadmill Walk","setIndex":0,"durationMin":12.5,"speedKmh":4.5,"inclineLevel":6}]}]}
    """#

    private func workout(titled title: String, in ctx: ModelContext) throws -> Workout {
        try #require(try ctx.fetch(FetchDescriptor<Workout>()).first { $0.title == title })
    }

    @Test func importsWorkoutsAndSets() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Kolkata"))
        let ctx = try makeContext()
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())

        let added = try HistoryImporter.importHistory(context: ctx, data: Data(twoWorkouts.utf8), calendar: calendar)
        #expect(added == 2)
        #expect(try ctx.fetchCount(FetchDescriptor<Workout>()) == 2)

        let pull = try workout(titled: "Test Pull", in: ctx)
        #expect(pull.planDay?.name == "Pull")
        #expect(pull.source == .movemate)
        #expect(calendar.component(.hour, from: pull.startedAt) == 12)
        #expect(calendar.dateComponents([.year, .month, .day], from: pull.startedAt)
                == DateComponents(year: 2026, month: 3, day: 2))
        #expect(pull.finishedAt == pull.startedAt.addingTimeInterval(50 * 60))
        #expect(pull.durationMinutes == 50)

        // Exercises in first-appearance order, targetSets = set count, rows in file order.
        #expect(pull.sortedExercises.map { $0.exercise?.name } == ["Lat Pulldown", "Seated Row"])
        #expect(pull.sortedExercises.map(\.targetSets) == [2, 1])
        let lat = try #require(pull.sortedExercises.first)
        #expect(lat.sortedSets.map(\.rowOrder) == [0, 1])
        #expect(lat.sortedSets.map(\.setIndex) == [0, 1])
        #expect(lat.sortedSets.map(\.weightKg) == [11, 10])
        #expect(lat.sortedSets.map(\.reps) == [7, 8])
        #expect(pull.sets.count == 3)
        #expect(pull.sets.allSatisfy { $0.completedAt == pull.startedAt && $0.workout === pull })
        #expect(pull.sets.allSatisfy { $0.workoutExercise?.workout === pull })

        let walk = try workout(titled: "Test Walk", in: ctx)
        #expect(walk.planDay == nil)
        let cardio = try #require(walk.sets.first)
        #expect(cardio.inclinePercent == 6)
        #expect(cardio.durationMinutes == 12.5)
        #expect(cardio.speedKmh == 4.5)
        #expect(cardio.reps == nil && cardio.weightKg == nil)
    }

    @Test func matchesPlanDayAndExerciseByTrimmedName() throws {
        let json = #"""
        {"version":1,"workouts":[{"date":"2026-03-02","title":"T","planDay":" pull ","durationMin":40,"source":"movemate","sets":[
          {"exercise":"lat pulldown ","setIndex":0,"weightKg":11,"reps":7}]}]}
        """#
        let ctx = try makeContext()
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        try HistoryImporter.importHistory(context: ctx, data: Data(json.utf8))
        let imported = try workout(titled: "T", in: ctx)
        #expect(imported.planDay?.name == "Pull")
        #expect(imported.sets.first?.exercise?.name == "Lat Pulldown")
        #expect(try ctx.fetchCount(FetchDescriptor<Exercise>()) == 36)
    }

    @Test func unknownPlanDayLeavesWorkoutAdHoc() throws {
        let json = #"""
        {"version":1,"workouts":[{"date":"2026-03-02","title":"T","planDay":"Nonexistent","durationMin":40,"source":"movemate","sets":[]}]}
        """#
        let ctx = try makeContext()
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        try HistoryImporter.importHistory(context: ctx, data: Data(json.utf8))
        #expect(try workout(titled: "T", in: ctx).planDay == nil)
    }

    @Test func unknownExerciseIsCreated() throws {
        let json = #"""
        {"version":1,"workouts":[{"date":"2026-03-02","title":"T","planDay":null,"durationMin":40,"source":"movemate","sets":[
          {"exercise":"Zercher Squat","setIndex":0,"weightKg":30,"reps":5}]}]}
        """#
        let ctx = try makeContext()
        try HistoryImporter.importHistory(context: ctx, data: Data(json.utf8))
        let exercise = try #require(try ctx.fetch(FetchDescriptor<Exercise>()).first)
        #expect(exercise.name == "Zercher Squat")
        #expect(exercise.equipment == "other")
        #expect(exercise.primaryMuscles == [])
        #expect(exercise.defaultRestSeconds == 90)
    }

    @Test func missingDurationFinishesAtStart() throws {
        let json = #"""
        {"version":1,"workouts":[{"date":"2026-03-02","title":"T","planDay":null,"source":"movemate","sets":[]}]}
        """#
        let ctx = try makeContext()
        try HistoryImporter.importHistory(context: ctx, data: Data(json.utf8))
        let imported = try workout(titled: "T", in: ctx)
        #expect(imported.finishedAt == imported.startedAt)
        #expect(imported.durationMinutes == nil)
    }

    @Test func importingTwiceAddsNothing() throws {
        let ctx = try makeContext()
        #expect(try HistoryImporter.importHistory(context: ctx, data: Data(twoWorkouts.utf8)) == 2)
        #expect(try HistoryImporter.importHistory(context: ctx, data: Data(twoWorkouts.utf8)) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<Workout>()) == 2)
        #expect(try ctx.fetchCount(FetchDescriptor<WorkoutSet>()) == 4)
        #expect(try ctx.fetchCount(FetchDescriptor<WorkoutExercise>()) == 3)
    }

    @Test func badDateNamesTheField() throws {
        let json = #"""
        {"version":1,"workouts":[{"date":"18/12/2026","title":"T","planDay":null,"durationMin":40,"source":"movemate","sets":[]}]}
        """#
        let ctx = try makeContext()
        #expect(throws: PlanImportError.invalidFile(field: "workouts[0].date", reason: "expected yyyy-MM-dd")) {
            try HistoryImporter.importHistory(context: ctx, data: Data(json.utf8))
        }
        #expect(try ctx.fetchCount(FetchDescriptor<Workout>()) == 0)
    }

    @Test func impossibleDateIsRejected() throws {
        let json = #"""
        {"version":1,"workouts":[{"date":"2026-02-30","title":"T","planDay":null,"durationMin":40,"source":"movemate","sets":[]}]}
        """#
        let ctx = try makeContext()
        #expect(throws: PlanImportError.invalidFile(field: "workouts[0].date", reason: "expected yyyy-MM-dd")) {
            try HistoryImporter.importHistory(context: ctx, data: Data(json.utf8))
        }
    }

    @Test func emptyExerciseNameIsRejectedBeforeAnythingIsInserted() throws {
        let json = #"""
        {"version":1,"workouts":[
          {"date":"2026-03-02","title":"Fine","planDay":null,"durationMin":40,"source":"movemate","sets":[
            {"exercise":"Lat Pulldown","setIndex":0,"weightKg":11,"reps":7}]},
          {"date":"2026-03-03","title":"Bad","planDay":null,"durationMin":40,"source":"movemate","sets":[
            {"exercise":"  ","setIndex":0,"weightKg":11,"reps":7}]}]}
        """#
        let ctx = try makeContext()
        #expect(throws: PlanImportError.invalidFile(field: "workouts[1].sets[0].exercise", reason: "name is empty")) {
            try HistoryImporter.importHistory(context: ctx, data: Data(json.utf8))
        }
        #expect(try ctx.fetchCount(FetchDescriptor<Workout>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<Exercise>()) == 0)
    }

    @Test func malformedFileNamesTheField() throws {
        let json = #"""
        {"version":1,"workouts":[{"date":"2026-03-02","title":"T","planDay":null,"durationMin":40,"source":"movemate","sets":[
          {"exercise":"Lat Pulldown","setIndex":"zero"}]}]}
        """#
        let ctx = try makeContext()
        #expect {
            try HistoryImporter.importHistory(context: ctx, data: Data(json.utf8))
        } throws: { error in
            guard case let PlanImportError.invalidFile(field, _) = error else { return false }
            return field == "workouts[0].sets[0].setIndex"
        }
    }

    @Test(.enabled(if: FileManager.default.fileExists(atPath: realHistoryURL.path(percentEncoded: false))))
    func realHistoryFileIfPresent() throws {
        let ctx = try makeContext()
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        let data = try Data(contentsOf: realHistoryURL)
        #expect(try HistoryImporter.importHistory(context: ctx, data: data) == 3)
        #expect(try ctx.fetchCount(FetchDescriptor<WorkoutSet>()) == 65)
    }
}
