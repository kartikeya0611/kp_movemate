import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct PlanImporterTests {
    @Test func seedsRealPlan() throws {
        let ctx = try makeContext()
        #expect(try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData()))
        #expect(try ctx.fetchCount(FetchDescriptor<PlanDay>()) == 5)
        #expect(try ctx.fetchCount(FetchDescriptor<Exercise>()) == 36)
        let days = try ctx.fetch(FetchDescriptor<PlanDay>(sortBy: [SortDescriptor(\.sortOrder)]))
        let pull = try #require(days.first)
        #expect(pull.name == "Pull")
        #expect(pull.sortedExercises.first?.exercise?.name == "Lat Pulldown")
        #expect(pull.sortedExercises.first?.restSeconds == 150)
        let walk = try #require(pull.sortedExercises.last)
        #expect(walk.exercise?.kind == .cardio && walk.repRangeLow == nil)
        #expect(pull.sortedExercises[1].exercise?.isUnilateral == true)
    }

    @Test func seedTwiceKeepsCounts() throws {
        let ctx = try makeContext()
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        #expect(try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData()) == false)
        #expect(try ctx.fetchCount(FetchDescriptor<PlanDay>()) == 5)
        #expect(try ctx.fetchCount(FetchDescriptor<PlanExercise>()) == 49)
    }

    @Test func skipsWhenAnyDayExists() throws {
        let ctx = try makeContext()
        ctx.insert(PlanDay(name: "Mine", sortOrder: 1, notes: nil))
        #expect(try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData()) == false)
        #expect(try ctx.fetchCount(FetchDescriptor<Exercise>()) == 0)
    }

    @Test func caseInsensitiveExerciseMatch() throws {
        let json = #"""
        {"version":1,
         "exercises":[
           {"name":"Lat Pulldown","primaryMuscles":["lats"],"equipment":"cable","isUnilateral":false,"defaultRestSeconds":90,"formCues":[]},
           {"name":"lat pulldown","primaryMuscles":["lats"],"equipment":"cable","isUnilateral":false,"defaultRestSeconds":90,"formCues":[]}],
         "planDays":[{"name":"A","sortOrder":1,"exercises":[
           {"exercise":"LAT PULLDOWN","targetSets":3,"repRangeLow":8,"repRangeHigh":12,"restSeconds":90,"notes":""}]}]}
        """#
        let ctx = try makeContext()
        try PlanImporter.seedIfEmpty(context: ctx, planData: Data(json.utf8))
        #expect(try ctx.fetchCount(FetchDescriptor<Exercise>()) == 1)
        let item = try #require(try ctx.fetch(FetchDescriptor<PlanExercise>()).first)
        #expect(item.exercise?.name == "Lat Pulldown")
    }

    @Test func unknownExerciseThrows() throws {
        let json = #"""
        {"version":1,"exercises":[],
         "planDays":[{"name":"A","sortOrder":1,"exercises":[
           {"exercise":"Nope","targetSets":3,"repRangeLow":8,"repRangeHigh":12,"restSeconds":90,"notes":""}]}]}
        """#
        let ctx = try makeContext()
        #expect(throws: PlanImportError.unknownExercise(name: "Nope", day: "A")) {
            try PlanImporter.seedIfEmpty(context: ctx, planData: Data(json.utf8))
        }
        #expect(try ctx.fetchCount(FetchDescriptor<PlanDay>()) == 0)
    }

    @Test func reusesExistingExerciseByName() throws {
        let ctx = try makeContext()
        let existing = Exercise(name: "lat pulldown", primaryMuscles: ["lats"], equipment: "cable",
                                formCues: [], isUnilateral: false, defaultRestSeconds: 90)
        ctx.insert(existing)
        try ctx.save()
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        #expect(try ctx.fetchCount(FetchDescriptor<Exercise>()) == 36)
        let pull = try #require(try ctx.fetch(FetchDescriptor<PlanDay>(sortBy: [SortDescriptor(\.sortOrder)])).first)
        #expect(pull.sortedExercises.first?.exercise?.id == existing.id)
    }

    @Test func trimsNames() throws {
        let json = #"""
        {"version":1,
         "exercises":[
           {"name":" Lat Pulldown ","primaryMuscles":[" lats "],"equipment":"cable","isUnilateral":false,"defaultRestSeconds":90,"formCues":[]}],
         "planDays":[{"name":"A","sortOrder":1,"exercises":[
           {"exercise":"lat pulldown","targetSets":3,"repRangeLow":8,"repRangeHigh":12,"restSeconds":90,"notes":""}]}]}
        """#
        let ctx = try makeContext()
        try PlanImporter.seedIfEmpty(context: ctx, planData: Data(json.utf8))
        let exercise = try #require(try ctx.fetch(FetchDescriptor<Exercise>()).first)
        #expect(exercise.name == "Lat Pulldown")
        #expect(exercise.primaryMuscles == ["lats"])
    }
}
