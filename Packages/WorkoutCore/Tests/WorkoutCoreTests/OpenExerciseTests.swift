import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct OpenExerciseTests {
    let ctx: ModelContext
    let workout: Workout
    let items: [WorkoutExercise]
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    init() throws {
        ctx = try makeContext()
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        let pull = try #require(try ctx.fetch(FetchDescriptor<PlanDay>()).first { $0.name == "Pull" })
        workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        items = workout.sortedExercises
    }

    private func finish(_ item: WorkoutExercise, at seconds: TimeInterval) {
        for set in item.sets { set.completedAt = t0.addingTimeInterval(seconds) }
    }

    @Test func startsWithFirstExercise() {
        #expect(OpenExercise.current(in: workout) == items[0].id)
    }

    @Test func reopeningTheScreenReturnsToTheExerciseInProgress() {
        items[3].sortedSets[0].completedAt = t0
        #expect(OpenExercise.current(in: workout) == items[3].id)
    }

    @Test func staysOpenWhileUnfinished() {
        items[0].sortedSets[0].completedAt = t0
        #expect(OpenExercise.afterChange(open: items[0].id, justCompleted: [], in: workout) == items[0].id)
    }

    @Test func finishingOpensTheNext() {
        finish(items[0], at: 1)
        #expect(OpenExercise.afterChange(open: items[0].id, justCompleted: [items[0].id], in: workout) == items[1].id)
    }

    @Test func finishingOneTakenOutOfOrderReturnsToTheFirstUnfinished() {
        finish(items[2], at: 1)
        #expect(OpenExercise.afterChange(open: items[2].id, justCompleted: [items[2].id], in: workout) == items[0].id)
    }

    @Test func finishingAnotherExerciseOnTheWatchLeavesTheOpenOne() {
        finish(items[0], at: 1)
        #expect(OpenExercise.afterChange(open: items[2].id, justCompleted: [items[0].id], in: workout) == items[2].id)
    }

    @Test func aFinishedExerciseOpenedAgainStaysOpen() {
        finish(items[0], at: 1)
        #expect(OpenExercise.afterChange(open: items[0].id, justCompleted: [], in: workout) == items[0].id)
    }

    @Test func removingTheOpenExerciseOpensTheCurrent() throws {
        let removed = items[0].id
        try WorkoutSession.remove(items[0], in: ctx)
        #expect(OpenExercise.afterChange(open: removed, justCompleted: [], in: workout) == items[1].id)
    }

    @Test func nothingIsOpenWhenAllIsDone() throws {
        for item in items { finish(item, at: 1) }
        let last = try #require(items.last).id
        #expect(OpenExercise.afterChange(open: last, justCompleted: [last], in: workout) == nil)
    }

    @Test func addingAnExerciseWhenAllIsDoneOpensIt() throws {
        for item in items { finish(item, at: 1) }
        let exercise = try #require(items[0].exercise)
        let added = try WorkoutSession.addExercise(exercise, to: workout, completedAt: nil, in: ctx)
        #expect(OpenExercise.afterChange(open: nil, justCompleted: [], in: workout) == added.id)
    }

    @Test func setCountsOfOneExerciseCountAPairOnce() {
        let single = items[1]
        #expect(WorkoutSummary.setCounts(single) == (0, 2))
        single.sortedSets[0].completedAt = t0
        #expect(WorkoutSummary.setCounts(single) == (0, 2))
        single.sortedSets[1].completedAt = t0
        #expect(WorkoutSummary.setCounts(single) == (1, 2))
    }
}
