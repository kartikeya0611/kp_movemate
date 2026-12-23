import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct LaunchSetupTests {
    private let oneWorkout = #"""
    {"version":1,"workouts":[
      {"date":"2026-03-02","title":"Test Pull","planDay":null,"durationMin":50,"source":"movemate","sets":[
        {"exercise":"Lat Pulldown","setIndex":0,"weightKg":11,"reps":7}]}]}
    """#

    /// A throwaway defaults store so tests never touch the real one.
    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: UUID().uuidString))
    }

    @Test func freshInstallSeedsAndSetsFlag() throws {
        let ctx = try makeContext()
        let defaults = try makeDefaults()

        try LaunchSetup.seedPlanIfNeeded(context: ctx, defaults: defaults, planData: seedPlanData())

        #expect(try ctx.fetchCount(FetchDescriptor<PlanDay>()) == 5)
        #expect(defaults.bool(forKey: LaunchSetup.planSeededKey))
    }

    @Test func existingPlanJustSetsFlag() throws {
        let ctx = try makeContext()
        let defaults = try makeDefaults()
        ctx.insert(PlanDay(name: "Existing", sortOrder: 0, notes: nil))
        try ctx.save()

        try LaunchSetup.seedPlanIfNeeded(context: ctx, defaults: defaults, planData: seedPlanData())

        #expect(try ctx.fetchCount(FetchDescriptor<PlanDay>()) == 1)
        #expect(defaults.bool(forKey: LaunchSetup.planSeededKey))
    }

    @Test func flagSetSkipsSeedingEvenWhenEmpty() throws {
        let ctx = try makeContext()
        let defaults = try makeDefaults()
        defaults.set(true, forKey: LaunchSetup.planSeededKey)

        try LaunchSetup.seedPlanIfNeeded(context: ctx, defaults: defaults, planData: seedPlanData())

        #expect(try ctx.fetchCount(FetchDescriptor<PlanDay>()) == 0)
    }

    @Test func failedSeedingLeavesFlagFalse() throws {
        let ctx = try makeContext()
        let defaults = try makeDefaults()

        #expect(throws: (any Error).self) {
            try LaunchSetup.seedPlanIfNeeded(context: ctx, defaults: defaults, planData: Data("not json".utf8))
        }
        #expect(defaults.bool(forKey: LaunchSetup.planSeededKey) == false)
    }

    @Test func historyLoadsOnceThenFlag() throws {
        let ctx = try makeContext()
        let defaults = try makeDefaults()
        defaults.set(true, forKey: LaunchSetup.planSeededKey)
        let data = Data(oneWorkout.utf8)

        try LaunchSetup.loadHistoryIfNeeded(context: ctx, defaults: defaults, historyData: data)
        try LaunchSetup.loadHistoryIfNeeded(context: ctx, defaults: defaults, historyData: data)

        #expect(try ctx.fetchCount(FetchDescriptor<Workout>()) == 1)
        #expect(defaults.bool(forKey: LaunchSetup.historyLoadedKey))
    }

    @Test func missingHistoryLeavesFlagFalse() throws {
        let ctx = try makeContext()
        let defaults = try makeDefaults()
        defaults.set(true, forKey: LaunchSetup.planSeededKey)

        try LaunchSetup.loadHistoryIfNeeded(context: ctx, defaults: defaults, historyData: nil)

        #expect(defaults.bool(forKey: LaunchSetup.historyLoadedKey) == false)
    }

    @Test func failedHistoryLeavesFlagFalse() throws {
        let ctx = try makeContext()
        let defaults = try makeDefaults()
        defaults.set(true, forKey: LaunchSetup.planSeededKey)

        #expect(throws: (any Error).self) {
            try LaunchSetup.loadHistoryIfNeeded(context: ctx, defaults: defaults, historyData: Data("not json".utf8))
        }
        #expect(defaults.bool(forKey: LaunchSetup.historyLoadedKey) == false)
        #expect(try ctx.fetchCount(FetchDescriptor<Workout>()) == 0)
    }

    @Test func historyWaitsForPlanSeed() throws {
        let ctx = try makeContext()
        let defaults = try makeDefaults()

        try LaunchSetup.loadHistoryIfNeeded(context: ctx, defaults: defaults, historyData: Data(oneWorkout.utf8))

        #expect(try ctx.fetchCount(FetchDescriptor<Workout>()) == 0)
        #expect(defaults.bool(forKey: LaunchSetup.historyLoadedKey) == false)
    }

    @Test func historyLoadsOnTheLaunchAfterTheSeedSucceeds() throws {
        let ctx = try makeContext()
        let defaults = try makeDefaults()
        let data = Data(oneWorkout.utf8)

        try LaunchSetup.loadHistoryIfNeeded(context: ctx, defaults: defaults, historyData: data)
        try LaunchSetup.seedPlanIfNeeded(context: ctx, defaults: defaults, planData: seedPlanData())
        try LaunchSetup.loadHistoryIfNeeded(context: ctx, defaults: defaults, historyData: data)

        #expect(try ctx.fetchCount(FetchDescriptor<Workout>()) == 1)
        #expect(defaults.bool(forKey: LaunchSetup.historyLoadedKey))
    }

    @Test func firstLaunchLoadMakesNoUndoRecord() throws {
        let ctx = try makeContext()
        let defaults = try makeDefaults()
        defaults.set(true, forKey: LaunchSetup.planSeededKey)

        try LaunchSetup.loadHistoryIfNeeded(context: ctx, defaults: defaults, historyData: Data(oneWorkout.utf8))

        #expect(try ctx.fetchCount(FetchDescriptor<Workout>()) == 1)
        #expect(ImportUndo.load(defaults: defaults) == nil)
    }
}
