import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

/// Which drawings flash: only those of exercises that a tick has just finished.
@MainActor
struct SetProgressTests {
    let ctx: ModelContext
    let workout: Workout
    /// Lat Pulldown, 3 sets.
    let item: WorkoutExercise
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    init() throws {
        ctx = try makeContext()
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        let pull = try #require(try ctx.fetch(FetchDescriptor<PlanDay>()).first { $0.name == "Pull" })
        workout = try WorkoutSession.start(day: pull, at: t0, in: ctx)
        item = workout.sortedExercises[0]
    }

    private func tick(_ sets: some Sequence<WorkoutSet>, at date: Date? = nil) {
        for set in sets { set.completedAt = date ?? t0 }
    }

    private func flashes(since old: SetProgress, after seconds: TimeInterval = 0, reduceMotion: Bool = false) -> Set<UUID> {
        SetProgress(workout).finishedByTick(
            since: old, at: t0.addingTimeInterval(seconds), reduceMotion: reduceMotion)
    }

    @Test func theLastTickFlashes() {
        tick(item.sortedSets.prefix(2))
        let old = SetProgress(workout)
        tick(item.sortedSets.suffix(1))
        #expect(flashes(since: old) == [item.id])
    }

    @Test func anEarlierTickDoesNot() {
        let old = SetProgress(workout)
        tick(item.sortedSets.prefix(1))
        #expect(flashes(since: old).isEmpty)
        #expect(SetProgress(workout) != old, "but the screen hears of it")
    }

    @Test func deletingTheLastUntickedRowDoesNot() throws {
        tick(item.sortedSets.prefix(2))
        let old = SetProgress(workout)
        try WorkoutSession.deleteSet(item.sortedSets[2], in: ctx)
        #expect(WorkoutSummary.isComplete(item))
        #expect(flashes(since: old).isEmpty)
    }

    @Test func openingTheScreenOnFinishedExercisesDoesNot() {
        tick(item.sets)
        #expect(flashes(since: SetProgress(workout)).isEmpty)
    }

    @Test func aFinishedExerciseThatIsNewInTheListDoesNot() throws {
        let old = SetProgress(workout)
        let exercise = try #require(item.exercise)
        _ = try WorkoutSession.addExercise(exercise, to: workout, completedAt: t0, in: ctx)
        #expect(flashes(since: old).isEmpty)
    }

    @Test func reduceMotionStopsIt() {
        let old = SetProgress(workout)
        tick(item.sets)
        #expect(flashes(since: old, reduceMotion: true).isEmpty)
    }

    @Test func severalSetsFromTheWatchAtOnceFlashOnce() {
        let old = SetProgress(workout)
        let other = workout.sortedExercises[2]
        tick(item.sets)
        tick(other.sets, at: t0.addingTimeInterval(-3))
        #expect(flashes(since: old) == [item.id, other.id])
    }

    /// Ticked on the Watch while the app was away: the screen hears of it only when it is back.
    @Test func aTickFromAWhileAgoDoesNot() {
        let old = SetProgress(workout)
        tick(item.sets)
        #expect(flashes(since: old, after: 4) == [item.id])
        #expect(flashes(since: old, after: 60).isEmpty)
    }

    @Test func aWatchClockAFewSecondsAheadStillFlashes() {
        let old = SetProgress(workout)
        tick(item.sets, at: t0.addingTimeInterval(2))
        #expect(flashes(since: old) == [item.id])
    }

    @Test func untickingBeforeTheFlashStopsIt() throws {
        let old = SetProgress(workout)
        tick(item.sets)
        #expect(flashes(since: old) == [item.id])
        item.sortedSets[0].completedAt = nil
        #expect(flashes(since: old).isEmpty)
    }

    @Test func removingOrReplacingAnExerciseDoesNot() throws {
        tick(item.sortedSets.prefix(2))
        let old = SetProgress(workout)
        let other = try #require(workout.sortedExercises[1].exercise)
        try WorkoutSession.replaceExercise(item, with: other, completedAt: nil, in: ctx)
        #expect(flashes(since: old).isEmpty)
        try WorkoutSession.remove(workout.sortedExercises[0], in: ctx)
        #expect(flashes(since: old).isEmpty)
    }

    @Test func knowsWhichExercisesThereAreAndWhichAreFinished() {
        tick(item.sets)
        let progress = SetProgress(workout)
        #expect(progress.all == Set(workout.exercises.map(\.id)))
        #expect(progress.completed == [item.id])
    }
}
