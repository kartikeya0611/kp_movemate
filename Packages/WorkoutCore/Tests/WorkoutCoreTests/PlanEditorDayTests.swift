import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct PlanEditorDayTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    /// A store seeded with the real plan: Pull, Push, Legs, Upper, Delts + Arms.
    private func seededContext() throws -> ModelContext {
        let ctx = try makeContext()
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        return ctx
    }

    private func days(_ ctx: ModelContext) throws -> [PlanDay] {
        PlanImporter.inPlanOrder(try ctx.fetch(FetchDescriptor<PlanDay>()))
    }

    private func day(_ name: String, _ ctx: ModelContext) throws -> PlanDay {
        try #require(try days(ctx).first { $0.name == name })
    }

    /// Starts a workout from `day`, ticks its first set and finishes it.
    @discardableResult
    private func logDay(_ day: PlanDay, at date: Date, in ctx: ModelContext) throws -> Workout {
        let workout = try WorkoutSession.start(day: day, at: date, in: ctx)
        let set = try #require(workout.sortedExercises.first?.sortedSets.first)
        try tickFilled(set, at: date.addingTimeInterval(60), in: ctx)
        try WorkoutSession.finish(workout, at: date.addingTimeInterval(3600), in: ctx)
        return workout
    }

    // MARK: Adding and renaming

    @Test func addDayGoesLast() throws {
        let ctx = try seededContext()

        let core = try PlanEditor.addDay(named: "  Core ", in: ctx)

        #expect(core.name == "Core")
        #expect(core.sortOrder == 6)
        #expect(core.exercises.isEmpty)
        #expect(try days(ctx).map(\.name).last == "Core")
        #expect(!ctx.hasChanges)
    }

    @Test func addDayRefusesBadNames() throws {
        let ctx = try seededContext()

        #expect(throws: PlanEditorError.emptyName) { try PlanEditor.addDay(named: "  ", in: ctx) }
        #expect(throws: PlanEditorError.nameTaken("Pull")) { try PlanEditor.addDay(named: " pull ", in: ctx) }
        #expect(try days(ctx).count == 5)
    }

    @Test func renameTrimsAndSaves() throws {
        let ctx = try seededContext()
        let pull = try day("Pull", ctx)
        let rows = pull.sortedExercises.map(\.id)
        let order = pull.sortOrder

        try PlanEditor.rename(pull, to: " Back day ", in: ctx)

        #expect(pull.name == "Back day")
        #expect(pull.sortedExercises.map(\.id) == rows)
        #expect(pull.sortOrder == order)
        #expect(!ctx.hasChanges)
    }

    @Test func renameAllowsOwnNameInOtherCapitals() throws {
        let ctx = try seededContext()
        let pull = try day("Pull", ctx)

        try PlanEditor.rename(pull, to: "PULL", in: ctx)

        #expect(pull.name == "PULL")
    }

    @Test func renameRefusesAnotherDaysName() throws {
        let ctx = try seededContext()
        let pull = try day("Pull", ctx)

        #expect(throws: PlanEditorError.nameTaken("Push")) { try PlanEditor.rename(pull, to: "push", in: ctx) }
        #expect(pull.name == "Pull")
    }

    @Test func errorsReadAsSentences() {
        #expect(PlanEditorError.emptyName.localizedDescription == "Give the day a name.")
        #expect(PlanEditorError.nameTaken("Pull").localizedDescription == "You already have a day called Pull.")
    }

    // MARK: Order

    @Test func setDayOrderRenumbers() throws {
        let ctx = try seededContext()
        let reversed = Array(try days(ctx).reversed())

        try PlanEditor.setDayOrder(reversed, in: ctx)

        #expect(reversed.map(\.sortOrder) == [1, 2, 3, 4, 5])
        #expect(try days(ctx).map(\.name) == reversed.map(\.name))
        #expect(!ctx.hasChanges)
    }

    @Test func reorderFixesRepeatedNumbers() throws {
        let ctx = try seededContext()
        try day("Push", ctx).sortOrder = 1
        try ctx.save()
        let expected = try days(ctx).map(\.name).filter { $0 != "Legs" }

        try PlanEditor.deleteDay(try day("Legs", ctx), in: ctx)

        #expect(try days(ctx).map(\.name) == expected)
        #expect(try days(ctx).map(\.sortOrder) == [1, 2, 3, 4])
    }

    @Test func addDayFixesGapsAndRepeats() throws {
        let ctx = try seededContext()
        try day("Push", ctx).sortOrder = 1
        try day("Delts + Arms", ctx).sortOrder = 9
        try ctx.save()
        let expected = try days(ctx).map(\.name) + ["Core"]

        try PlanEditor.addDay(named: "Core", in: ctx)

        #expect(try days(ctx).map(\.name) == expected)
        #expect(try days(ctx).map(\.sortOrder) == [1, 2, 3, 4, 5, 6])
    }

    // MARK: Deleting

    @Test func deleteDayKeepsLoggedWorkouts() throws {
        let ctx = try seededContext()
        let pull = try day("Pull", ctx)
        let workout = try logDay(pull, at: start, in: ctx)
        let setCount = workout.sets.count
        let exerciseCount = workout.exercises.count
        let libraryCount = try ctx.fetchCount(FetchDescriptor<Exercise>())

        try PlanEditor.deleteDay(pull, in: ctx)

        let workouts = try ctx.fetch(FetchDescriptor<Workout>())
        #expect(workouts.map(\.id) == [workout.id])
        #expect(workout.planDay == nil)
        #expect(workout.title == "Pull")
        #expect(workout.sets.count == setCount)
        #expect(workout.exercises.count == exerciseCount)
        #expect(try ctx.fetch(FetchDescriptor<PlanExercise>()).allSatisfy { $0.planDay != nil })
        #expect(try ctx.fetchCount(FetchDescriptor<Exercise>()) == libraryCount)
        #expect(try days(ctx).map(\.name) == ["Push", "Legs", "Upper", "Delts + Arms"])
        #expect(try days(ctx).map(\.sortOrder) == [1, 2, 3, 4])
        #expect(!ctx.hasChanges)
    }

    @Test func deleteDayKeepsWorkoutInProgress() throws {
        let ctx = try seededContext()
        let pull = try day("Pull", ctx)
        let workout = try WorkoutSession.start(day: pull, at: start, in: ctx)
        let setCount = workout.sets.count
        let exerciseCount = workout.exercises.count

        try PlanEditor.deleteDay(pull, in: ctx)

        let unfinished = try #require(try WorkoutSession.unfinished(in: ctx))
        #expect(unfinished.id == workout.id)
        #expect(unfinished.planDay == nil)
        #expect(unfinished.exercises.count == exerciseCount)
        #expect(unfinished.sets.count == setCount)
        let set = try #require(unfinished.sortedExercises.first?.sortedSets.first)
        set.reps = 8
        try WorkoutSession.tick(set, at: start.addingTimeInterval(60), in: ctx)
        #expect(set.isCompleted)
    }

    @Test func deleteDayLeavesOtherDaysLinks() throws {
        let ctx = try seededContext()
        let push = try day("Push", ctx)
        let workout = try logDay(push, at: start, in: ctx)

        try PlanEditor.deleteDay(try day("Pull", ctx), in: ctx)

        #expect(workout.planDay?.id == push.id)
    }

    @Test func linkedWorkoutCountCounts() throws {
        let ctx = try seededContext()
        let pull = try day("Pull", ctx)
        try logDay(pull, at: start, in: ctx)
        try logDay(pull, at: start.addingTimeInterval(86_400), in: ctx)
        // Still in progress, so it isn't in History yet and isn't counted.
        _ = try WorkoutSession.start(day: pull, at: start.addingTimeInterval(172_800), in: ctx)

        #expect(try PlanEditor.linkedWorkoutCount(pull, in: ctx) == 2)
        #expect(try PlanEditor.linkedWorkoutCount(try day("Legs", ctx), in: ctx) == 0)
    }

    @Test func addAfterDeletingEveryDay() throws {
        let ctx = try seededContext()
        for day in try days(ctx) {
            try PlanEditor.deleteDay(day, in: ctx)
        }

        let core = try PlanEditor.addDay(named: "Core", in: ctx)

        #expect(core.sortOrder == 1)
        let defaults = InMemoryDefaults()
        defaults.set(true, forKey: LaunchSetup.planSeededKey)
        try LaunchSetup.seedPlanIfNeeded(context: ctx, defaults: defaults, planData: seedPlanData())
        #expect(try days(ctx).map(\.name) == ["Core"])
    }

    // MARK: Failing saves

    /// The "save failed … Code=513" line this prints in the test log is expected.
    @Test func failedSaveRollsBack() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "test.store")
        let writable = ModelContext(try WorkoutStore.makeContainer(url: url))
        try PlanImporter.seedIfEmpty(context: writable, planData: seedPlanData())
        let expected = try days(writable).map(\.name)

        // The same store opened read-only, so that every save fails.
        let schema = Schema(versionedSchema: WorkoutSchemaV2.self)
        let readOnly = ModelContext(try ModelContainer(
            for: schema, configurations: ModelConfiguration(schema: schema, url: url, allowsSave: false)
        ))
        let pull = try day("Pull", readOnly)

        #expect(throws: (any Error).self) { try PlanEditor.rename(pull, to: "Back", in: readOnly) }
        #expect(throws: (any Error).self) { try PlanEditor.deleteDay(pull, in: readOnly) }

        #expect(readOnly.hasChanges == false)
        #expect(try days(readOnly).map(\.name) == expected)
        #expect(try days(readOnly).map(\.sortOrder) == [1, 2, 3, 4, 5])
    }
}
