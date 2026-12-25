import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct PlanEditorExerciseTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    /// A store seeded with the real plan.
    private func seededContext() throws -> ModelContext {
        let ctx = try makeContext()
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        return ctx
    }

    private func day(_ name: String, _ ctx: ModelContext) throws -> PlanDay {
        try #require(try ctx.fetch(FetchDescriptor<PlanDay>()).first { $0.name == name })
    }

    private func exercise(_ name: String, _ ctx: ModelContext) throws -> Exercise {
        try #require(try ctx.fetch(FetchDescriptor<Exercise>()).first { $0.name == name })
    }

    /// The first exercise of Pull: Lat Pulldown, 3 sets of 8–12.
    private func pulldown(_ ctx: ModelContext) throws -> PlanExercise {
        try #require(try day("Pull", ctx).sortedExercises.first)
    }

    private func numbers(_ day: PlanDay) -> [Int] { day.sortedExercises.map(\.sortOrder) }

    // MARK: Adding

    @Test func addStrengthExercise() throws {
        let ctx = try seededContext()
        let pull = try day("Pull", ctx)
        let press = try exercise("Leg Press", ctx)
        let count = pull.exercises.count

        let item = try PlanEditor.addExercise(press, to: pull, in: ctx)

        #expect(pull.sortedExercises.last?.id == item.id)
        #expect(pull.exercises.count == count + 1)
        #expect(numbers(pull) == Array(0...count))
        #expect(item.exercise?.id == press.id)
        #expect(item.targetSets == 3)
        #expect(item.repRangeLow == 8)
        #expect(item.repRangeHigh == 12)
        #expect(item.restSeconds == press.defaultRestSeconds)
        #expect(item.notes == "")
        #expect(item.supersetGroup == nil)
        #expect(!ctx.hasChanges)
    }

    @Test func addCardioExercise() throws {
        let ctx = try seededContext()
        let walk = try exercise("Treadmill Incline Walk", ctx)

        let item = try PlanEditor.addExercise(walk, to: try day("Pull", ctx), in: ctx)

        #expect(item.targetSets == 1)
        #expect(item.repRangeLow == nil)
        #expect(item.repRangeHigh == nil)
    }

    // MARK: Removing and reordering

    @Test func removeRenumbers() throws {
        let ctx = try seededContext()
        let pull = try day("Pull", ctx)
        let second = pull.sortedExercises[1]
        let library = try #require(second.exercise)
        let expected = pull.sortedExercises.map(\.id).filter { $0 != second.id }

        try PlanEditor.remove(second, in: ctx)

        #expect(pull.sortedExercises.map(\.id) == expected)
        #expect(numbers(pull) == Array(0..<expected.count))
        #expect(try exercise(library.name, ctx).id == library.id)
        #expect(!ctx.hasChanges)
    }

    @Test func removeOneOfTwoSameExercises() throws {
        let ctx = try seededContext()
        let pull = try day("Pull", ctx)
        let original = try pulldown(ctx)
        try PlanEditor.setSets(5, for: original, in: ctx)
        let added = try PlanEditor.addExercise(try exercise("Lat Pulldown", ctx), to: pull, in: ctx)

        try PlanEditor.remove(added, in: ctx)

        let first = try pulldown(ctx)
        #expect(first.id == original.id)
        #expect(first.targetSets == 5)
        #expect(first.repRangeLow == 8)
        #expect(first.repRangeHigh == 12)
        #expect(first.restSeconds == 150)
        #expect(pull.exercises.filter { $0.exercise?.name == "Lat Pulldown" }.count == 1)
    }

    @Test func setExerciseOrderRenumbers() throws {
        let ctx = try seededContext()
        let pull = try day("Pull", ctx)
        let reversed = Array(pull.sortedExercises.reversed())

        try PlanEditor.setExerciseOrder(reversed, in: ctx)

        #expect(pull.sortedExercises.map(\.id) == reversed.map(\.id))
        #expect(numbers(pull) == Array(0..<reversed.count))
        #expect(!ctx.hasChanges)
    }

    // MARK: Targets

    @Test(arguments: [(4, 4), (0, 1), (11, 10)])
    func setsClamp(asked: Int, saved: Int) throws {
        let ctx = try seededContext()
        let item = try pulldown(ctx)

        try PlanEditor.setSets(asked, for: item, in: ctx)

        #expect(item.targetSets == saved)
        #expect(!ctx.hasChanges)
    }

    @Test(arguments: [(120, 120), (-15, 0), (615, 600)])
    func restClamps(asked: Int, saved: Int) throws {
        let ctx = try seededContext()
        let item = try pulldown(ctx)

        try PlanEditor.setRest(seconds: asked, for: item, in: ctx)

        #expect(item.restSeconds == saved)
        #expect(!ctx.hasChanges)
    }

    @Test func lowestRepsPushHighest() throws {
        let ctx = try seededContext()
        let item = try pulldown(ctx)

        try PlanEditor.setLowestReps(15, for: item, in: ctx)

        #expect(item.repRangeLow == 15)
        #expect(item.repRangeHigh == 15)
        #expect(!ctx.hasChanges)
    }

    @Test func highestRepsPullLowest() throws {
        let ctx = try seededContext()
        let item = try pulldown(ctx)

        try PlanEditor.setHighestReps(6, for: item, in: ctx)

        #expect(item.repRangeLow == 6)
        #expect(item.repRangeHigh == 6)
        #expect(!ctx.hasChanges)
    }

    @Test func repsClamp() throws {
        let ctx = try seededContext()
        let item = try pulldown(ctx)

        try PlanEditor.setLowestReps(0, for: item, in: ctx)
        try PlanEditor.setHighestReps(51, for: item, in: ctx)

        #expect(item.repRangeLow == 1)
        #expect(item.repRangeHigh == 50)
    }

    @Test func oneEndOfARangeFillsTheOther() throws {
        let ctx = try seededContext()
        let item = try pulldown(ctx)
        item.repRangeLow = nil
        item.repRangeHigh = nil
        try ctx.save()

        try PlanEditor.setLowestReps(9, for: item, in: ctx)
        #expect([item.repRangeLow, item.repRangeHigh] == [9, 9])

        item.repRangeLow = nil
        try ctx.save()
        try PlanEditor.setHighestReps(7, for: item, in: ctx)
        #expect([item.repRangeLow, item.repRangeHigh] == [7, 7])
    }

    @Test func addRepRangeSets8To12() throws {
        let ctx = try seededContext()
        let item = try PlanEditor.addExercise(
            try exercise("Treadmill Incline Walk", ctx), to: try day("Pull", ctx), in: ctx)

        try PlanEditor.addRepRange(to: item, in: ctx)

        #expect(item.repRangeLow == 8)
        #expect(item.repRangeHigh == 12)
        #expect(!ctx.hasChanges)
    }

    @Test func editsKeepOtherFields() throws {
        let ctx = try seededContext()
        let item = try pulldown(ctx)
        item.supersetGroup = 2
        item.notes = "slow"
        item.targetSets = 12   // more than the editor allows, as an import can
        item.restSeconds = 100
        try ctx.save()

        try PlanEditor.setLowestReps(9, for: item, in: ctx)

        #expect(item.repRangeLow == 9)
        #expect(item.supersetGroup == 2)
        #expect(item.notes == "slow")
        #expect(item.targetSets == 12)
        #expect(item.restSeconds == 100)
    }

    // MARK: With the rest of the app

    @Test func editsDontTouchWorkoutInProgress() throws {
        let ctx = try seededContext()
        let pull = try day("Pull", ctx)
        let workout = try WorkoutSession.start(day: pull, at: start, in: ctx)
        let exercises = workout.sortedExercises.map(\.id)
        let targets = workout.sortedExercises.map(\.targetSets)
        let setCount = workout.sets.count

        try PlanEditor.setSets(6, for: try pulldown(ctx), in: ctx)
        try PlanEditor.remove(pull.sortedExercises[1], in: ctx)
        try PlanEditor.addExercise(try exercise("Leg Press", ctx), to: pull, in: ctx)

        #expect(workout.sortedExercises.map(\.id) == exercises)
        #expect(workout.sortedExercises.map(\.targetSets) == targets)
        #expect(workout.sets.count == setCount)
    }

    @Test func newDayCanBeTrained() throws {
        let ctx = try seededContext()
        let core = try PlanEditor.addDay(named: "Core", in: ctx)
        try PlanEditor.addExercise(try exercise("Lat Pulldown", ctx), to: core, in: ctx)
        try PlanEditor.addExercise(try exercise("Leg Press", ctx), to: core, in: ctx)

        let workout = try WorkoutSession.start(day: core, at: start, in: ctx)

        #expect(workout.sortedExercises.count == 2)
        #expect(workout.sortedExercises.map(\.sets.count) == [3, 3])
    }

    @Test func importAfterHandEditsDoesWhatPreviewSays() throws {
        let ctx = try seededContext()
        try PlanEditor.setSets(4, for: try pulldown(ctx), in: ctx)
        let read = try ImportFile.read(data: seedPlanData())
        guard case let .plan(file) = read.file else {
            Issue.record("The seed file is not a plan")
            return
        }

        let preview = try PlanImporter.preview(file, source: read.source, context: ctx)
        let pull = try #require(preview.changedDays.first { $0.name == "Pull" })
        #expect(pull.lines.contains("Lat Pulldown: 4→3 sets"))

        try PlanImporter.apply(file, source: read.source, removingMissingDays: false, context: ctx)

        #expect(try pulldown(ctx).targetSets == 3)
        let again = try PlanImporter.preview(file, source: read.source, context: ctx)
        #expect(again.hasChanges(removingMissing: false) == false)
    }

    @Test func editsSurviveReopening() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "test.store")
        let ctx = ModelContext(try WorkoutStore.makeContainer(url: url))
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        let core = try PlanEditor.addDay(named: "Core", in: ctx)
        let item = try PlanEditor.addExercise(try exercise("Leg Press", ctx), to: core, in: ctx)
        try PlanEditor.setSets(4, for: item, in: ctx)

        let reopened = ModelContext(try WorkoutStore.makeContainer(url: url))

        let saved = try day("Core", reopened).sortedExercises
        #expect(saved.map(\.id) == [item.id])
        #expect(saved.first?.exercise?.name == "Leg Press")
        #expect(saved.first?.targetSets == 4)
    }
}
