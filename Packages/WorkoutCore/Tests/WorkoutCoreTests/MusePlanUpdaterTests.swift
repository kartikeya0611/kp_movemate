import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct MusePlanUpdaterTests {
    private func result(_ receipt: String, _ status: PlanResult.Status, _ detail: String = "") -> PlanResult {
        PlanResult(receipt: receipt, status: status, detail: detail)
    }

    /// Does what `apply` does for one plan up to the moment the app is killed: the note is written and,
    /// when `applied`, the plan is changed, but nothing after that is recorded.
    private func killWhileApplying(_ plan: WaitingPlan, applied: Bool, in store: MuseStore) throws {
        let read = try MusePlan.read(plan.json)
        let preview = try PlanImporter.preview(read.plan.file, source: read.source, context: store.ctx)
        let before = try store.picture()
        store.memory.unfinishedUpdate = MusePlanUpdate(
            receivedAt: plan.receivedAt, receipts: [plan.receipt], addedDays: preview.addedDays,
            changedDays: preview.changedDays, unchangedDays: preview.unchangedDays,
            libraryLines: preview.libraryLines, before: before, after: before)
        if applied {
            try PlanImporter.apply(read.plan.file, source: read.source, removingMissingDays: false, context: store.ctx)
        }
    }

    // MARK: Applying

    @Test func appliesOnePlan() throws {
        let store = try MuseStore()
        store.memory.lineIsSeen = true
        let before = try store.picture()
        let plan = try musePlan("a", days: [("Pull", "Lat Pulldown", 5)], newExercises: ["Machine Curl"])
        try store.apply(plan)

        #expect(try store.day("Pull").sortedExercises.map(\.targetSets) == [5])
        let update = try #require(store.memory.lastUpdate)
        #expect(update.receipts == ["a"])
        #expect(update.receivedAt == plan.receivedAt)
        #expect(update.addedDays.isEmpty)
        #expect(update.changedDays.map(\.name) == ["Pull"])
        #expect(update.changedDays[0].lines.contains("− Cable Row"))
        #expect(update.libraryLines == ["New: Machine Curl"])
        #expect(update.before == before)
        #expect(try update.after == store.picture())
        #expect(store.memory.unfinishedUpdate == nil)
        #expect(store.memory.lineIsSeen == false)
        #expect(store.memory.handledReceipts == ["a"])
        #expect(store.memory.unreported == [result("a", .applied)])
        #expect(store.memory.problem == nil)
    }

    @Test func severalPlansAreOneUpdate() throws {
        let store = try MuseStore()
        let before = try store.picture()
        // Handed over newest first; the oldest is applied first.
        try store.apply(
            try musePlan("legs", minute: 2, days: [("Legs", "Leg Press", 6)], order: 2),
            try musePlan("pull", minute: 1, days: [("Pull", "Lat Pulldown", 5)]))
        #expect(try store.day("Pull").exercises.first?.targetSets == 5)
        #expect(try store.day("Legs").exercises.first?.targetSets == 6)
        #expect(store.memory.lastUpdate?.receipts == ["pull", "legs"])
        #expect(store.memory.lastUpdate?.changedDays.map(\.name) == ["Pull", "Legs"])

        try store.undo()
        #expect(try store.picture() == before)
        #expect(store.memory.unreported == [
            result("pull", .applied), result("legs", .applied), result("pull", .undone), result("legs", .undone),
        ])
    }

    @Test func newestWinsForTheSameDay() throws {
        let store = try MuseStore()
        let before = try store.picture()
        try store.apply(
            try musePlan("new", minute: 2, days: [("Pull", "Lat Pulldown", 7)]),
            try musePlan("old", minute: 1, days: [("Pull", "Lat Pulldown", 5)]))
        #expect(try store.day("Pull").exercises.first?.targetSets == 7)
        let days = try #require(store.memory.lastUpdate?.changedDays)
        #expect(days.map(\.name) == ["Pull"])
        #expect(days[0].lines.contains("Lat Pulldown: 5→7 sets"))
        #expect(days[0].lines.contains("− Cable Row"))
        try store.undo()
        #expect(try store.picture() == before)
    }

    @Test func addedDayChangedByALaterPlanStaysOneEntry() throws {
        let store = try MuseStore()
        try store.apply(
            try musePlan("a", minute: 1, days: [("Core", "Cable Row", 2)], order: 4),
            try musePlan("b", minute: 2, days: [("core", "Cable Row", 4)], order: 4))
        let update = try #require(store.memory.lastUpdate)
        #expect(update.addedDays == [.init(name: "Core", lines: ["+ Cable Row 2×8–12", "Cable Row: 2→4 sets"])])
        #expect(update.changedDays.isEmpty)
    }

    @Test func badPlanInTheMiddleDoesNotStopTheOthers() throws {
        let store = try MuseStore()
        let bad = try musePlan("bad", minute: 2, days: [("Upper", "Nobody Knows This", 3)])
        try store.apply(
            try musePlan("a", minute: 1, days: [("Pull", "Lat Pulldown", 5)]), bad,
            try musePlan("c", minute: 3, days: [("Legs", "Leg Press", 6)], order: 2))
        #expect(store.memory.lastUpdate?.receipts == ["a", "c"])
        #expect(store.memory.handledReceipts == ["a", "bad", "c"])
        #expect(store.memory.unreported.map(\.status) == [.applied, .rejected, .applied])
        let problem = try #require(store.memory.problem)
        #expect(problem.receivedAt == bad.receivedAt)
        #expect(problem.reason.hasPrefix("'Nobody Knows This' isn't in"))
        #expect(store.memory.unreported[1].detail == problem.reason)
        #expect(try store.day("Upper").exercises.first?.exercise?.name == "Cable Row")
    }

    @Test func aBadPlanAloneKeepsTheEarlierUndo() throws {
        let store = try MuseStore()
        try store.apply(try musePlan("a", days: [("Pull", "Lat Pulldown", 5)]))
        let earlier = store.memory.lastUpdate
        store.memory.lineIsSeen = true
        try store.apply(WaitingPlan(receipt: "bad", receivedAt: .now, json: "{"))
        #expect(store.memory.lastUpdate == earlier)
        #expect(store.memory.problem != nil)
        #expect(store.memory.lineIsSeen == false)
        // The next usable plan replaces the message.
        try store.apply(try musePlan("c", minute: 5, days: [("Pull", "Lat Pulldown", 6)]))
        #expect(store.memory.problem == nil)
    }

    @Test func aReceiptIsUsedOnce() throws {
        let store = try MuseStore()
        let plan = try musePlan("a", days: [("Pull", "Lat Pulldown", 5)])
        try store.apply(plan, plan)
        #expect(store.memory.unreported == [result("a", .applied)])
        try store.undo()
        let undone = try store.picture()
        try store.apply(plan)
        #expect(try store.picture() == undone)
        #expect(store.memory.lastUpdate == nil)
    }

    @Test func unchangedPlanKeepsTheEarlierUndo() throws {
        let store = try MuseStore()
        try store.apply(try musePlan("a", days: [("Pull", "Lat Pulldown", 5)]))
        let earlier = store.memory.lastUpdate
        store.memory.lineIsSeen = true
        let picture = try store.picture()
        try store.apply(try musePlan("b", minute: 1, days: [("Pull", "Lat Pulldown", 5)]))
        #expect(store.memory.lastUpdate == earlier)
        #expect(store.memory.lineIsSeen)
        #expect(store.memory.unreported.last == result("b", .unchanged))
        #expect(try store.picture() == picture)
    }

    @Test func namesMatchIgnoringCaseAndSpaces() throws {
        let store = try MuseStore()
        let pull = try store.day("Pull").id
        let pulldown = try store.exercise("Lat Pulldown").id
        try store.apply(try musePlan("a", days: [(" pull ", "LAT pulldown", 5)], newExercises: ["cable ROW "]))
        #expect(try store.days().count == 3)
        #expect(try store.library().count == 3)
        #expect(try store.day("Pull").id == pull)
        #expect(try store.day("Pull").exercises.first?.exercise?.id == pulldown)
        #expect(try store.exercise("Cable Row").defaultRestSeconds == 60)
    }

    @Test func waitsWhileAWorkoutIsUnfinished() throws {
        let store = try MuseStore()
        #expect(try MusePlanUpdater.canApply(in: store.ctx))
        let workout = try store.logWorkout(from: "Pull", of: "Lat Pulldown", finished: false)
        #expect(try MusePlanUpdater.canApply(in: store.ctx) == false)
        let picture = try store.picture()
        let plan = try musePlan("a", days: [("Pull", "Lat Pulldown", 5)])
        try store.apply(plan)
        #expect(try store.picture() == picture)
        #expect(store.memory.handledReceipts.isEmpty)
        workout.finishedAt = .now
        try store.apply(plan)
        #expect(store.memory.handledReceipts == ["a"])
    }

    @Test func pendingEditsAreKept() throws {
        let store = try MuseStore()
        try store.day("Upper").notes = "Typed just now"
        try store.apply(
            WaitingPlan(receipt: "bad", receivedAt: .now, json: "{"),
            try musePlan("a", days: [("Pull", "Lat Pulldown", 5)]))
        #expect(store.ctx.hasChanges == false)
        try store.undo()
        #expect(try store.day("Upper").notes == "Typed just now")
    }

    // MARK: Logged workouts

    @Test func finishedWorkoutsNeverChange() throws {
        let store = try MuseStore()
        let workout = try store.logWorkout(from: "Pull", of: "Lat Pulldown")
        let sets = workout.sets.map(\.id).sorted()
        func check() throws {
            #expect(workout.title == "Pull")
            #expect(workout.planDay?.name == "Pull")
            #expect(workout.sets.map(\.id).sorted() == sets)
            #expect(workout.sets.allSatisfy { $0.weightKg == 40 && $0.exercise?.name == "Lat Pulldown" })
            #expect(workout.exercises.map(\.targetSets) == [2])
        }
        try store.apply(try musePlan("a", days: [("Pull", "Leg Press", 5)], removeDays: ["Upper"]))
        try check()
        try MusePlanUpdater.answerRemoval(remove: true, in: store.ctx, memory: store.memory)
        try check()
        try store.undo()
        try check()
    }

    @Test func workoutFromAnAddedDaySurvivesUndo() throws {
        let store = try MuseStore()
        try store.apply(try musePlan(
            "a", days: [("Arms", "Machine Curl", 3), ("Pull", "Unused Move", 3)], order: 4,
            newExercises: ["Machine Curl", "Unused Move"]))
        let workout = try store.logWorkout(from: "Arms", of: "Machine Curl")
        try store.undo()
        #expect(try store.days().map(\.name) == ["Pull", "Legs", "Upper"])
        #expect(workout.planDay == nil)
        #expect(workout.title == "Arms")
        #expect(workout.sets.count == 2)
        #expect(workout.sets.allSatisfy { $0.exercise?.name == "Machine Curl" })
        #expect(try store.library().map(\.name).sorted() == ["Cable Row", "Lat Pulldown", "Leg Press", "Machine Curl"])
    }

    // MARK: Cut off half way

    @Test(arguments: [true, false]) func killedBeforeRecording(applied: Bool) throws {
        let store = try MuseStore()
        let start = try store.picture()
        let plan = try musePlan("a", days: [("Pull", "Lat Pulldown", 5), ("Arms", "Cable Row", 2)])
        try killWhileApplying(plan, applied: applied, in: store)
        let lines = store.memory.unfinishedUpdate

        try store.apply(plan)
        let update = try #require(store.memory.lastUpdate)
        #expect(update.receipts == ["a"])
        #expect(update.changedDays == lines?.changedDays)
        #expect(update.addedDays == lines?.addedDays)
        #expect(update.unchangedDays.isEmpty)
        #expect(store.memory.unreported == [result("a", .applied)])
        #expect(store.memory.unfinishedUpdate == nil)
        try store.undo()
        #expect(try store.picture() == start)
    }

    @Test func killedBeforeTheLastStep() throws {
        let store = try MuseStore()
        let start = try store.picture()
        let plan = try musePlan("a", days: [("Pull", "Lat Pulldown", 5)])
        try killWhileApplying(plan, applied: true, in: store)
        store.memory.handledReceipts = ["a"]
        // Nothing is waiting any more, but the update still has to be finished.
        try store.apply()
        #expect(store.memory.lastUpdate?.before == start)
        #expect(try store.memory.lastUpdate?.after == store.picture())
        #expect(store.memory.unfinishedUpdate == nil)
    }

    @Test func cutOffBeforeAnyChangeKeepsTheEarlierUndo() throws {
        let store = try MuseStore()
        try store.apply(try musePlan("a", days: [("Pull", "Lat Pulldown", 5)]))
        let earlier = store.memory.lastUpdate
        try killWhileApplying(try musePlan("b", minute: 1, days: [("Pull", "Lat Pulldown", 6)]), applied: false, in: store)
        // The inbox no longer has the plan, so nothing was changed and nothing will be.
        try store.apply()
        #expect(store.memory.lastUpdate == earlier)
        #expect(store.memory.unfinishedUpdate == nil)
    }

    /// The first plan of a batch was applied and the second one can't be saved.
    @Test func failureInTheMiddleOfABatchKeepsOneUndo() throws {
        try withTemporaryStore { url in
            let store = try MuseStore(context: ModelContext(try WorkoutStore.makeContainer(url: url)))
            let start = try store.picture()
            try killWhileApplying(try musePlan("a", days: [("Pull", "Lat Pulldown", 5)]), applied: true, in: store)
            store.memory.handledReceipts = ["a"]
            let second = try musePlan("b", minute: 1, days: [("Legs", "Leg Press", 6)], order: 2)
            let readOnly = try makeReadOnlyContext(url: url)
            #expect(throws: (any Error).self) { try MusePlanUpdater.apply([second], in: readOnly, memory: store.memory) }
            // What was applied can be undone already.
            #expect(store.memory.lastUpdate?.receipts == ["a"])
            #expect(store.memory.lastUpdate?.before == start)
            #expect(store.memory.handledReceipts == ["a"])

            let again = ModelContext(try WorkoutStore.makeContainer(url: url))
            try MusePlanUpdater.apply([second], in: again, memory: store.memory)
            #expect(store.memory.lastUpdate?.receipts == ["a", "b"])
            try MusePlanUpdater.undo(in: again, memory: store.memory)
            #expect(try PlanPicture.take(in: again) == start)
        }
    }

    @Test func undoOfTheEarlierUpdateAfterAKill() throws {
        let store = try MuseStore()
        let start = try store.picture()
        try store.apply(try musePlan("a", days: [("Pull", "Lat Pulldown", 5)]))
        let next = try musePlan("b", minute: 1, days: [("Legs", "Leg Press", 6)], order: 2)
        try killWhileApplying(next, applied: true, in: store)
        try store.undo()
        #expect(try store.picture() == start)
        #expect(store.memory.unfinishedUpdate == nil)
        // The plan that was cut off is still waiting and is used as usual.
        try store.apply(next)
        #expect(store.memory.lastUpdate?.before == start)
    }

    @Test func failedSaveStopsAndLeavesThePlanWaiting() throws {
        try withTemporaryStore { url in
            _ = try MuseStore(context: ModelContext(try WorkoutStore.makeContainer(url: url)))
            let ctx = try makeReadOnlyContext(url: url)
            let memory = MuseMemory(defaults: InMemoryDefaults())
            let before = try PlanPicture.take(in: ctx)
            let bad = WaitingPlan(receipt: "bad", receivedAt: .distantPast, json: "{")
            let plan = try musePlan("a", days: [("Pull", "Lat Pulldown", 5)])
            #expect(throws: (any Error).self) { try MusePlanUpdater.apply([bad, plan], in: ctx, memory: memory) }
            #expect(try PlanPicture.take(in: ctx) == before)
            #expect(memory.handledReceipts == ["bad"])
            #expect(memory.unreported.map(\.receipt) == ["bad"])
            #expect(memory.lastUpdate == nil)
            #expect(memory.unfinishedUpdate == nil)
        }
    }

    /// The "save failed … Code=513" lines this and the test above print in the test log are expected.
    /// The store is opened again first, as after a restart: with nothing loaded yet, SwiftData's own
    /// `rollback()` can stop the app if rows are read after their day was changed.
    @Test func failedUndoCanBeTriedAgain() throws {
        try withTemporaryStore { url in
            let defaults: UserDefaults
            let before: PlanPicture
            do {
                let store = try MuseStore(context: ModelContext(try WorkoutStore.makeContainer(url: url)))
                try store.logWorkout(from: "Upper", of: "Cable Row")
                before = try store.picture()
                try store.apply(try musePlan(
                    "a", days: [("Pull", "Lat Pulldown", 5), ("Arms", "Machine Curl", 3)],
                    newExercises: ["Machine Curl"], removeDays: ["Upper"]))
                let workout = try store.logWorkout(from: "Arms", of: "Cable Row")
                #expect(workout.planDay?.name == "Arms")
                defaults = store.defaults
            }
            let ctx = try makeReadOnlyContext(url: url)
            let memory = MuseMemory(defaults: defaults)
            let update = memory.lastUpdate
            let current = try PlanPicture.take(in: ModelContext(ctx.container))
            #expect(throws: (any Error).self) { try MusePlanUpdater.undo(in: ctx, memory: memory) }
            #expect(throws: (any Error).self) { try MusePlanUpdater.answerRemoval(remove: true, in: ctx, memory: memory) }
            #expect(memory.lastUpdate == update)
            #expect(memory.unfinishedUpdate == nil)
            #expect(memory.removalQuestion?.days == ["Upper"])
            #expect(memory.unreported == [result("a", .applied)])
            #expect(try PlanPicture.take(in: ctx) == current)

            // With a store that can save again, the same Undo works.
            let writable = ModelContext(try WorkoutStore.makeContainer(url: url))
            try MusePlanUpdater.undo(in: writable, memory: memory)
            #expect(try PlanPicture.take(in: writable) == before)
        }
    }

    // MARK: Removing days

    @Test func removalWithChangesIsOneUndo() throws {
        let store = try MuseStore()
        let workout = try store.logWorkout(from: "Upper", of: "Cable Row")
        let before = try store.picture()
        let plan = try musePlan("a", days: [("Pull", "Lat Pulldown", 5)], removeDays: ["UPPER ", "upper", "No Such Day"])
        try store.apply(plan)
        #expect(try store.days().count == 3)
        #expect(store.memory.removalQuestion == RemovalQuestion(
            days: ["Upper"], receipt: "a", isWholePlan: false, receivedAt: plan.receivedAt))
        #expect(store.memory.unreported == [result("a", .applied)])

        try MusePlanUpdater.answerRemoval(remove: true, in: store.ctx, memory: store.memory)
        #expect(try store.days().map(\.name) == ["Pull", "Legs"])
        #expect(workout.planDay == nil)
        #expect(store.memory.removalQuestion == nil)
        #expect(store.memory.unreported == [result("a", .applied)])
        let update = try #require(store.memory.lastUpdate)
        #expect(update.before == before)
        #expect(try update.after == store.picture())
        #expect(update.receipts == ["a"])
        #expect(update.changedDays.last == .init(name: "Upper", lines: ["Day removed"]))
        #expect(try MusePlanUpdater.hasHandEdits(in: store.ctx, memory: store.memory) == false)

        try store.undo()
        #expect(try store.picture() == before)
        #expect(workout.planDay?.name == "Upper")
        #expect(store.memory.unreported.last == result("a", .undone))
    }

    @Test func removalOnlyIsReportedWhenAnswered() throws {
        let store = try MuseStore()
        try store.apply(try musePlan("first", days: [("Pull", "Lat Pulldown", 5)]))
        let earlier = store.memory.lastUpdate
        store.memory.unreported = []
        store.memory.lineIsSeen = true
        try store.apply(try musePlan("a", minute: 1, removeDays: ["Upper"]))
        #expect(store.memory.handledReceipts == ["first", "a"])
        #expect(store.memory.unreported.isEmpty)
        #expect(store.memory.lastUpdate == earlier)
        #expect(store.memory.removalQuestion?.isWholePlan == true)
        #expect(store.memory.lineIsSeen == false)

        // Edited by hand while the question was open: Undo of the removal keeps that edit.
        try PlanEditor.setSets(9, for: try #require(try store.day("Legs").exercises.first), in: store.ctx)
        let before = try store.picture()
        try MusePlanUpdater.answerRemoval(remove: true, in: store.ctx, memory: store.memory)
        #expect(store.memory.unreported.map(\.status) == [.applied])
        #expect(store.memory.lastUpdate?.receipts == ["a"])
        try store.undo()
        #expect(try store.picture() == before)
        #expect(store.memory.unreported.map(\.status) == [.applied, .undone])
    }

    @Test func keepingChangesNothing() throws {
        let store = try MuseStore()
        let before = try store.picture()
        try store.apply(try musePlan("a", removeDays: ["Upper"]))
        try MusePlanUpdater.answerRemoval(remove: false, in: store.ctx, memory: store.memory)
        #expect(try store.picture() == before)
        #expect(store.memory.removalQuestion == nil)
        #expect(store.memory.lastUpdate == nil)
        #expect(store.memory.unreported == [result("a", .applied, "The user kept Upper.")])
    }

    @Test func unknownDaysAreIgnored() throws {
        let store = try MuseStore()
        try store.apply(try musePlan("a", removeDays: ["No Such Day"]))
        #expect(store.memory.removalQuestion == nil)
        #expect(store.memory.unreported == [result("a", .unchanged)])
    }

    @Test func aNewerPlanReplacesTheQuestion() throws {
        let store = try MuseStore()
        try store.apply(try musePlan("a", removeDays: ["Upper"]))
        try store.apply(try musePlan("b", minute: 1, removeDays: ["Legs"]))
        #expect(store.memory.removalQuestion?.days == ["Legs"])
        #expect(store.memory.unreported == [result("a", .rejected, "Replaced by a newer plan")])
        try store.apply(try musePlan("c", minute: 2, days: [("Pull", "Lat Pulldown", 5)]))
        #expect(store.memory.removalQuestion == nil)
        #expect(store.memory.unreported.map(\.status) == [.rejected, .applied, .rejected])
    }

    @Test func aBadPlanDoesNotReplaceTheQuestion() throws {
        let store = try MuseStore()
        try store.apply(try musePlan("a", removeDays: ["Upper"]))
        try store.apply(WaitingPlan(receipt: "bad", receivedAt: .now, json: "{"))
        #expect(store.memory.removalQuestion?.days == ["Upper"])
    }

    @Test func aLaterPlanInTheBatchKeepsItsDays() throws {
        let store = try MuseStore()
        try store.apply(
            try musePlan("a", minute: 1, removeDays: ["Upper", "Legs"]),
            try musePlan("b", minute: 2, days: [("legs", "Leg Press", 6)], order: 2))
        #expect(store.memory.removalQuestion?.days == ["Upper"])

        let other = try MuseStore()
        try other.apply(
            try musePlan("a", minute: 1, removeDays: ["Legs"]),
            try musePlan("b", minute: 2, days: [("Legs", "Leg Press", 6)], order: 2))
        #expect(other.memory.removalQuestion == nil)
        #expect(other.memory.unreported == [result("b", .applied), result("a", .rejected, "Replaced by a newer plan")])
    }

    @Test func undoClosesAnOpenQuestion() throws {
        let store = try MuseStore()
        try store.apply(try musePlan("a", days: [("Pull", "Lat Pulldown", 5)]))
        try store.apply(try musePlan("b", minute: 1, removeDays: ["Upper"]))
        try store.undo()
        #expect(store.memory.removalQuestion == nil)
        #expect(store.memory.unreported.suffix(2) == [result("a", .undone), result("b", .undone)])
    }

    @Test func killedWhileRemoving() throws {
        let store = try MuseStore()
        let before = try store.picture()
        let plan = try musePlan("a", removeDays: ["Upper"])
        try store.apply(plan)
        store.memory.unfinishedUpdate = MusePlanUpdate(
            receivedAt: plan.receivedAt, receipts: ["a"], addedDays: [],
            changedDays: [.init(name: "Upper", lines: ["Day removed"])], unchangedDays: [], libraryLines: [],
            before: before, after: before)
        try PlanEditor.deleteDay(try store.day("Upper"), in: store.ctx)
        // The question is still on screen after a restart, so it gets answered again.
        try MusePlanUpdater.answerRemoval(remove: true, in: store.ctx, memory: store.memory)
        #expect(store.memory.lastUpdate?.changedDays == [.init(name: "Upper", lines: ["Day removed"])])
        #expect(store.memory.unreported.map(\.status) == [.applied])
        try store.undo()
        #expect(try store.picture() == before)
    }

    // MARK: Hand edits and pasted plans

    @Test func handEditsAreNoticed() throws {
        let store = try MuseStore()
        #expect(try MusePlanUpdater.hasHandEdits(in: store.ctx, memory: store.memory) == false)
        try store.apply(try musePlan("a", days: [("Pull", "Lat Pulldown", 5)]))
        #expect(try MusePlanUpdater.hasHandEdits(in: store.ctx, memory: store.memory) == false)
        // Training from the plan is not an edit.
        try store.logWorkout(from: "Pull", of: "Lat Pulldown")
        #expect(try MusePlanUpdater.hasHandEdits(in: store.ctx, memory: store.memory) == false)
        let row = try #require(try store.day("Pull").exercises.first)
        try PlanEditor.setSets(6, for: row, in: store.ctx)
        #expect(try MusePlanUpdater.hasHandEdits(in: store.ctx, memory: store.memory))
        try PlanEditor.setSets(5, for: row, in: store.ctx)
        #expect(try MusePlanUpdater.hasHandEdits(in: store.ctx, memory: store.memory) == false)
    }

    /// The import screen calls `forgetUpdate()` after a pasted plan.
    @Test func aPastedPlanEndsTheUndo() throws {
        let store = try MuseStore()
        try store.apply(try musePlan("a", days: [("Pull", "Lat Pulldown", 5)]))
        store.memory.unfinishedUpdate = store.memory.lastUpdate
        MuseMemory(defaults: store.defaults).forgetUpdate()
        #expect(store.memory.lastUpdate == nil)
        #expect(store.memory.unfinishedUpdate == nil)
        let picture = try store.picture()
        try store.undo()
        #expect(try store.picture() == picture)
        #expect(store.memory.handledReceipts == ["a"])
    }

    // MARK: Memory

    @Test func memorySurvivesARestart() throws {
        let store = try MuseStore()
        try store.apply(
            try musePlan("a", days: [("Pull", "Lat Pulldown", 5)], removeDays: ["Upper"]),
            WaitingPlan(receipt: "bad", receivedAt: .now, json: "{"))
        let again = MuseMemory(defaults: store.defaults)
        #expect(again.lastUpdate != nil && again.lastUpdate == store.memory.lastUpdate)
        #expect(again.removalQuestion != nil && again.removalQuestion == store.memory.removalQuestion)
        #expect(again.problem != nil && again.problem == store.memory.problem)
        #expect(again.handledReceipts == ["a", "bad"])
        #expect(again.unreported.count == 2)
    }

    @Test func keepsTheLatestFiftyReceipts() {
        let memory = MuseMemory(defaults: InMemoryDefaults())
        memory.handledReceipts = (0..<60).map(String.init)
        #expect(memory.handledReceipts == (10..<60).map(String.init))
    }

    @Test func unreadableValuesCountAsAbsent() {
        let defaults = InMemoryDefaults()
        for key in MuseMemory.Key.allCases { defaults.set(Data(#"{"old":1}"#.utf8), forKey: key.rawValue) }
        let memory = MuseMemory(defaults: defaults)
        #expect(memory.lastUpdate == nil)
        #expect(memory.unfinishedUpdate == nil)
        #expect(memory.removalQuestion == nil)
        #expect(memory.problem == nil)
        #expect(memory.lineIsSeen == false)
        #expect(memory.handledReceipts.isEmpty)
        #expect(memory.unreported.isEmpty)
    }
}
