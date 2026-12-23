import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct ImportUndoTests {
    private let twoWorkouts = #"""
    {"version":1,"workouts":[
      {"date":"2026-03-02","title":"Test Pull","planDay":null,"durationMin":50,"source":"movemate","sets":[
        {"exercise":"Lat Pulldown","setIndex":0,"weightKg":11,"reps":7},
        {"exercise":"Brand New Move","setIndex":0,"weightKg":5,"reps":10}]},
      {"date":"2026-03-04","title":"Test Legs","planDay":null,"durationMin":40,"source":"movemate","sets":[
        {"exercise":"Lat Pulldown","setIndex":0,"weightKg":12,"reps":8}]}]}
    """#

    /// A throwaway defaults store so tests never touch the real one.
    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: UUID().uuidString))
    }

    /// Imports `twoWorkouts` into a store that already knows "Lat Pulldown", so "Brand New Move" is the one created exercise.
    private func importTwoWorkouts(into ctx: ModelContext) throws -> ImportReceipt {
        ctx.insert(Exercise(
            name: "Lat Pulldown", primaryMuscles: ["Back"], equipment: "Cable", formCues: [],
            isUnilateral: false, defaultRestSeconds: 90
        ))
        try ctx.save()
        let data = Data(twoWorkouts.utf8)
        let file = try HistoryFile.decode(from: data)
        let source = ImportSource(json: twoWorkouts, lineOffset: 0)
        return try HistoryImporter.apply(file, source: source, context: ctx)
    }

    private func exercise(named name: String, in ctx: ModelContext) throws -> Exercise? {
        try ctx.fetch(FetchDescriptor<Exercise>()).first { $0.name == name }
    }

    private func receipt() -> ImportReceipt {
        ImportReceipt(workoutIDs: [UUID(), UUID()], createdExerciseIDs: [UUID()], summary: "2 workouts added, 1 new exercise")
    }

    @Test func recordRoundTrips() throws {
        let defaults = try makeDefaults()
        let receipt = receipt()
        let date = Date(timeIntervalSince1970: 1_800_000_000)

        #expect(ImportUndo.load(defaults: defaults) == nil)
        ImportUndo.record(receipt, at: date, defaults: defaults)

        let loaded = try #require(ImportUndo.load(defaults: defaults))
        #expect(loaded.workoutIDs == receipt.workoutIDs)
        #expect(loaded.createdExerciseIDs == receipt.createdExerciseIDs)
        #expect(loaded.summary == receipt.summary)
        #expect(loaded.date == date)
    }

    @Test func recordReplacesThePreviousOne() throws {
        let defaults = try makeDefaults()
        ImportUndo.record(receipt(), at: .now, defaults: defaults)
        let second = receipt()
        ImportUndo.record(second, at: .now, defaults: defaults)

        #expect(ImportUndo.load(defaults: defaults)?.workoutIDs == second.workoutIDs)
    }

    @Test func undoRemovesOnlyListed() throws {
        let ctx = try makeContext()
        let defaults = try makeDefaults()
        let receipt = try importTwoWorkouts(into: ctx)
        let lat = try #require(try exercise(named: "Lat Pulldown", in: ctx))
        let kept = logWorkout(ctx, exercise: lat, startedAt: .now, sets: [(0, nil, .normal, 20, 8)])
        try ctx.save()
        ImportUndo.record(receipt, at: .now, defaults: defaults)

        let removed = try ImportUndo.undo(context: ctx, defaults: defaults)

        #expect(removed == 2)
        let left = try ctx.fetch(FetchDescriptor<Workout>())
        #expect(left.map(\.id) == [kept.id])
    }

    @Test func undoRemovesTheWorkoutsSetsAndSlots() throws {
        let ctx = try makeContext()
        let defaults = try makeDefaults()
        let receipt = try importTwoWorkouts(into: ctx)
        ImportUndo.record(receipt, at: .now, defaults: defaults)

        try ImportUndo.undo(context: ctx, defaults: defaults)

        #expect(try ctx.fetchCount(FetchDescriptor<WorkoutSet>()) == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<WorkoutExercise>()) == 0)
    }

    @Test func undoKeepsAppLoggedWorkouts() throws {
        let ctx = try makeContext()
        let defaults = try makeDefaults()
        let receipt = try importTwoWorkouts(into: ctx)
        let lat = try #require(try exercise(named: "Lat Pulldown", in: ctx))
        logWorkout(ctx, exercise: lat, startedAt: .now, sets: [(0, nil, .normal, 20, 8), (1, nil, .normal, 20, 6)])
        try ctx.save()
        ImportUndo.record(receipt, at: .now, defaults: defaults)

        try ImportUndo.undo(context: ctx, defaults: defaults)

        let left = try ctx.fetch(FetchDescriptor<Workout>())
        #expect(left.count == 1)
        #expect(left.first?.source == .app)
        #expect(left.first?.sets.count == 2)
        #expect(try ctx.fetchCount(FetchDescriptor<WorkoutSet>()) == 2)
    }

    @Test func undoRemovesUnusedCreatedExercise() throws {
        let ctx = try makeContext()
        let defaults = try makeDefaults()
        let receipt = try importTwoWorkouts(into: ctx)
        #expect(receipt.createdExerciseIDs.count == 1)
        ImportUndo.record(receipt, at: .now, defaults: defaults)

        try ImportUndo.undo(context: ctx, defaults: defaults)

        #expect(try exercise(named: "Brand New Move", in: ctx) == nil)
        // Exercises the import did not create stay.
        #expect(try exercise(named: "Lat Pulldown", in: ctx) != nil)
    }

    @Test func undoKeepsCreatedExerciseUsedByAnAppWorkout() throws {
        let ctx = try makeContext()
        let defaults = try makeDefaults()
        let receipt = try importTwoWorkouts(into: ctx)
        let created = try #require(try exercise(named: "Brand New Move", in: ctx))
        logWorkout(ctx, exercise: created, startedAt: .now, sets: [(0, nil, .normal, 5, 10)])
        try ctx.save()
        ImportUndo.record(receipt, at: .now, defaults: defaults)

        try ImportUndo.undo(context: ctx, defaults: defaults)

        #expect(try exercise(named: "Brand New Move", in: ctx) != nil)
    }

    @Test func undoKeepsCreatedExerciseUsedByAPlanDay() throws {
        let ctx = try makeContext()
        let defaults = try makeDefaults()
        let receipt = try importTwoWorkouts(into: ctx)
        let created = try #require(try exercise(named: "Brand New Move", in: ctx))
        let day = PlanDay(name: "Pull", sortOrder: 0, notes: nil)
        ctx.insert(day)
        let planned = PlanExercise(
            exercise: created, sortOrder: 0, targetSets: 3, repRangeLow: 8, repRangeHigh: 12, restSeconds: 90, notes: ""
        )
        ctx.insert(planned)
        planned.planDay = day
        try ctx.save()
        ImportUndo.record(receipt, at: .now, defaults: defaults)

        try ImportUndo.undo(context: ctx, defaults: defaults)

        #expect(try exercise(named: "Brand New Move", in: ctx) != nil)
        #expect(day.exercises.count == 1)
    }

    @Test func undoSkipsAlreadyDeleted() throws {
        let ctx = try makeContext()
        let defaults = try makeDefaults()
        let receipt = try importTwoWorkouts(into: ctx)
        let first = try #require(try ctx.fetch(FetchDescriptor<Workout>()).first { $0.id == receipt.workoutIDs[0] })
        ctx.delete(first)
        try ctx.save()
        ImportUndo.record(receipt, at: .now, defaults: defaults)

        let removed = try ImportUndo.undo(context: ctx, defaults: defaults)

        #expect(removed == 1)
        #expect(try ctx.fetchCount(FetchDescriptor<Workout>()) == 0)
        #expect(ImportUndo.load(defaults: defaults) == nil)
    }

    @Test func undoClearsRecord() throws {
        let ctx = try makeContext()
        let defaults = try makeDefaults()
        let receipt = try importTwoWorkouts(into: ctx)
        ImportUndo.record(receipt, at: .now, defaults: defaults)

        try ImportUndo.undo(context: ctx, defaults: defaults)

        #expect(ImportUndo.load(defaults: defaults) == nil)
    }

    @Test func undoWithoutRecordDoesNothing() throws {
        let ctx = try makeContext()
        let defaults = try makeDefaults()
        _ = try importTwoWorkouts(into: ctx)

        let removed = try ImportUndo.undo(context: ctx, defaults: defaults)

        #expect(removed == 0)
        #expect(try ctx.fetchCount(FetchDescriptor<Workout>()) == 2)
    }
}
