import Foundation
import SQLite3
import SwiftData
import Testing
@testable import WorkoutCore

/// The app being closed (or a save failing) half way through a step of a Muse update.
@MainActor
struct MuseCutOffTests {
    /// A step that can be cut off, with what comes before it.
    enum Step: CaseIterable {
        case applyOne, applyTwo, applyBad, applyUnchanged, askOnly, replaceQuestion
        case removeJoined, removeOnly, keep, undo, undoRemoval

        @MainActor func prepare(_ store: MuseStore) throws {
            switch self {
            case .applyOne, .applyTwo, .applyBad, .applyUnchanged, .askOnly: break
            case .replaceQuestion, .removeOnly, .keep: try store.apply(try musePlan("q", removeDays: ["Upper"]))
            case .removeJoined, .undo: try store.apply(Self.pullAndQuestion())
            case .undoRemoval:
                try store.apply(Self.pullAndQuestion())
                try MusePlanUpdater.answerRemoval(remove: true, in: store.ctx, memory: store.memory)
            }
        }

        @MainActor func run(_ store: MuseStore) throws {
            switch self {
            case .applyOne: try store.apply(Self.pullAndQuestion())
            case .applyTwo, .replaceQuestion:
                try store.apply(
                    try musePlan("a", minute: 1, days: [("Pull", "Lat Pulldown", 5)]),
                    try musePlan("b", minute: 2, days: [("Legs", "Leg Press", 6)], order: 2))
            case .applyBad: try store.apply(WaitingPlan(receipt: "bad", receivedAt: .distantPast, json: "{"))
            case .applyUnchanged: try store.apply(try musePlan("a", removeDays: ["No Such Day"]))
            case .askOnly: try store.apply(try musePlan("a", removeDays: ["Upper"]))
            case .removeJoined, .removeOnly:
                try MusePlanUpdater.answerRemoval(remove: true, in: store.ctx, memory: store.memory)
            case .keep: try MusePlanUpdater.answerRemoval(remove: false, in: store.ctx, memory: store.memory)
            case .undo, .undoRemoval: try store.undo()
            }
        }

        private static func pullAndQuestion() throws -> WaitingPlan {
            try musePlan("a", minute: 1, days: [("Pull", "Lat Pulldown", 5)], removeDays: ["Upper"])
        }
    }

    /// Everything the user or Muse can see, to compare whole states.
    private struct State: Equatable {
        var plan: PlanPicture
        var update: MusePlanUpdate?
        var question: RemovalQuestion?
        var problem: PlanProblem?
        var isSeen: Bool
        var handled: [String]
        var unreported: [PlanResult]

        @MainActor init(_ store: MuseStore) throws {
            plan = try store.picture()
            update = store.memory.lastUpdate
            question = store.memory.removalQuestion
            problem = store.memory.problem
            isSeen = store.memory.lineIsSeen
            handled = store.memory.handledReceipts
            unreported = store.memory.unreported
        }
    }

    private func setSets(_ sets: Int, day: String, in store: MuseStore) throws {
        try PlanEditor.setSets(sets, for: try #require(try store.day(day).exercises.first), in: store.ctx)
    }

    private func hasHandEdits(_ store: MuseStore) throws -> Bool {
        try MusePlanUpdater.hasHandEdits(in: store.ctx, memory: store.memory)
    }

    // MARK: Every boundary

    /// Closed at any moment, a step has either not happened or happened completely. The plan in the store decides which.
    @Test(arguments: Step.allCases) func closedAtAnyMoment(step: Step) throws {
        try withKillableStore { store, _, kills in
            try store.logWorkout(from: "Upper", of: "Cable Row")
            let trueStart = try store.picture()
            try step.prepare(store)
            store.memory.lineIsSeen = true
            let start = try State(store)
            let moments = try kills { try step.run(store) }
            let end = try State(store)
            #expect(moments.count >= 4)

            for (index, kill) in moments.enumerated() {
                let comment = Comment(rawValue: "\(step), moment \(index) of \(moments.count)")
                let restarted = try kill.restart()
                let state = try State(restarted)
                #expect(state.plan == kill.picture, comment)
                #expect(restarted.memory.unfinishedUpdate == nil, comment)
                if kill.picture == end.plan, end.plan != start.plan {
                    #expect(state == end, comment)
                } else if step == .applyTwo || step == .replaceQuestion, state != start {
                    // The first plan is complete and the second hasn't happened.
                    #expect(state.handled == start.handled + ["a"], comment)
                    #expect(state.update?.receipts == ["a"], comment)
                    #expect(state.update?.before == start.plan, comment)
                    #expect(state.update?.after == state.plan, comment)
                    #expect(state.unreported.first == PlanResult(receipt: "a", status: .applied), comment)
                    #expect(state.question == nil, comment)
                } else {
                    #expect(state == start || (state == end && end.plan == start.plan), comment)
                }

                // Settling again changes nothing.
                try MusePlanUpdater.settleCutOff(in: restarted.ctx, memory: restarted.memory)
                #expect(try State(restarted) == state, comment)

                // An edit from now on is noticed, and Undo goes back to the true start.
                #expect(try hasHandEdits(restarted) == false, comment)
                if state.update != nil {
                    try setSets(9, day: "Legs", in: restarted)
                    #expect(try hasHandEdits(restarted), comment)
                    try restarted.undo()
                }
                #expect(try restarted.picture() == trueStart, comment)
            }
        }
    }

    /// Settling can itself be cut off.
    @Test(arguments: [Step.applyOne, .removeJoined, .undo]) func closedWhileSettling(step: Step) throws {
        try withKillableStore { store, _, kills in
            try step.prepare(store)
            let cutOff = try kills { try step.run(store) }.afterSave
            let end = try State(store)
            let restarted = try cutOff.restart(settling: false)
            let copies = cutOff.storeURL.deletingLastPathComponent().appending(path: "copies")
            let moments = try WorkoutCoreTests.kills(
                during: { try MusePlanUpdater.settleCutOff(in: restarted.ctx, memory: restarted.memory) },
                of: restarted, at: cutOff.storeURL, copiesIn: copies)
            #expect(moments.isEmpty == false)
            for kill in moments {
                #expect(try State(kill.restart()) == end)
            }
        }
    }

    // MARK: What happens next

    @Test func aPlanThatDidNotHappenIsUsedNextTime() throws {
        try withKillableStore { store, _, kills in
            let start = try store.picture()
            let plan = try musePlan("a", days: [("Pull", "Lat Pulldown", 5)])
            let restarted = try kills { try store.apply(plan) }.beforeSave.restart()
            #expect(restarted.memory.handledReceipts.isEmpty)
            #expect(restarted.memory.lastUpdate == nil)
            try restarted.apply(plan)
            #expect(try restarted.day("Pull").exercises.first?.targetSets == 5)
            #expect(restarted.memory.unreported == [PlanResult(receipt: "a", status: .applied)])
            try restarted.undo()
            #expect(try restarted.picture() == start)
        }
    }

    @Test func aPlanThatHappenedIsNotUsedAgain() throws {
        try withKillableStore { store, _, kills in
            let start = try store.picture()
            let plan = try musePlan("a", days: [("Pull", "Lat Pulldown", 5)])
            let restarted = try kills { try store.apply(plan) }.afterSave.restart()
            try restarted.undo()
            try restarted.apply(plan)
            #expect(try restarted.picture() == start)
            #expect(restarted.memory.unreported.map(\.status) == [.applied, .undone])
        }
    }

    @Test func settlingIsNotBlockedByAnUnfinishedWorkout() throws {
        try withKillableStore { store, _, kills in
            let restarted = try kills { try store.apply(try musePlan("a", days: [("Pull", "Lat Pulldown", 5)])) }
                .afterSave.restart(settling: false)
            try restarted.logWorkout(from: "Pull", of: "Lat Pulldown", finished: false)
            try restarted.apply()
            #expect(restarted.memory.lastUpdate?.receipts == ["a"])
        }
    }

    /// The Watch or History can add or delete a workout before the step is settled. That isn't the step.
    @Test func aWorkoutLoggedMeanwhileDoesNotCount() throws {
        try withKillableStore { store, _, kills in
            let restarted = try kills { try store.apply(try musePlan("a", days: [("Pull", "Lat Pulldown", 5)])) }
                .beforeSave.restart(settling: false)
            try restarted.logWorkout(from: "Pull", of: "Lat Pulldown")
            try MusePlanUpdater.settleCutOff(in: restarted.ctx, memory: restarted.memory)
            #expect(restarted.memory.lastUpdate == nil)
            #expect(restarted.memory.handledReceipts.isEmpty)
        }
    }

    /// A bad plan and one that changes the plan, closed at any moment: "Your plan is unchanged" is never said when
    /// it isn't true, neither at the next launch nor after the rest of the batch.
    @Test(arguments: [1, 9]) func aBadPlanKnowsOfTheChangeAfterACutOff(minute: Int) throws {
        try withKillableStore { store, _, kills in
            let start = try store.picture()
            let bad = WaitingPlan(receipt: "bad", receivedAt: Date(timeIntervalSince1970: 1_780_000_300), json: "{")
            let good = try musePlan("a", minute: minute, days: [("Pull", "Lat Pulldown", 5)])
            let moments = try kills { try store.apply(bad, good) }
            #expect(moments.count >= 8)
            for (index, kill) in moments.enumerated() {
                let comment = Comment(rawValue: "minute \(minute), moment \(index) of \(moments.count)")
                let restarted = try kill.restart()
                if let problem = restarted.memory.problem {
                    #expect(problem.planWasChanged == (kill.picture != start), comment)
                }
                // At launch, before the inbox has handed the rest over again.
                try restarted.apply()
                try restarted.apply(bad, good)
                if let problem = restarted.memory.problem {
                    #expect(problem.planWasChanged == true, comment)
                } else {
                    // Only a usable plan that came after it clears the message.
                    #expect(minute == 9, comment)
                }

                // The next batch starts afresh.
                try restarted.apply(WaitingPlan(receipt: "later", receivedAt: .now, json: "{"))
                #expect(restarted.memory.problem?.planWasChanged == false, comment)
            }
        }
    }

    // MARK: Reported by the review

    @Test func undoCutOffAfterACutOffUpdate() throws {
        try withKillableStore { store, _, kills in
            try store.apply(try musePlan("a", days: [("Pull", "Lat Pulldown", 5)]))
            let second = try musePlan("b", minute: 1, days: [("Legs", "Leg Press", 6)], order: 2)
            let restarted = try kills { try store.apply(second) }.afterSave.restart()
            let copies = URL.temporaryDirectory.appending(path: UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: copies) }
            let url = try #require(restarted.ctx.container.configurations.first?.url)
            let again = try WorkoutCoreTests.kills(
                during: { try restarted.undo() }, of: restarted, at: url, copiesIn: copies
            ).afterSave.restart()
            let restored = try again.picture()
            #expect(again.memory.lastUpdate == nil)
            try again.apply()
            #expect(again.memory.lastUpdate == nil)
            try again.apply(try musePlan("c", minute: 2, days: [("Pull", "Lat Pulldown", 7)]))
            #expect(again.memory.lastUpdate?.before == restored)
        }
    }

    @Test(arguments: [true, false]) func handEditAfterACutOffIsNotMuses(isStillWaiting: Bool) throws {
        try withKillableStore { store, _, kills in
            try store.apply(try musePlan("a", days: [("Pull", "Lat Pulldown", 5)]))
            let earlier = store.memory.lastUpdate
            let second = try musePlan("b", minute: 1, days: [("Upper", "Cable Row", 6)], order: 3)
            let restarted = try kills { try store.apply(second) }.beforeSave.restart()
            try setSets(9, day: "Legs", in: restarted)
            let edited = try restarted.picture()
            if isStillWaiting {
                try restarted.apply(second)
                #expect(restarted.memory.lastUpdate?.receipts == ["b"])
                try restarted.undo()
                #expect(try restarted.picture() == edited)
            } else {
                try restarted.apply()
                #expect(restarted.memory.lastUpdate == earlier)
                #expect(try hasHandEdits(restarted))
            }
        }
    }

    @Test func aPlanIsNotUsedAgainAfterUndo() throws {
        try withKillableStore { store, _, kills in
            try store.apply(try musePlan("q", removeDays: ["Upper"]))
            let plan = try musePlan("b", minute: 1, days: [("Pull", "Lat Pulldown", 5)])
            let restarted = try kills { try store.apply(plan) }.afterSave.restart()
            try MusePlanUpdater.answerRemoval(remove: true, in: restarted.ctx, memory: restarted.memory)
            try restarted.undo()
            let undone = try restarted.picture()
            try restarted.apply(plan)
            #expect(try restarted.picture() == undone)
            #expect(restarted.memory.lastUpdate == nil)
        }
    }

    @Test func aDayThatWasKeptIsNotListedAsRemoved() throws {
        try withKillableStore { store, _, kills in
            try store.apply(try musePlan("a", days: [("Pull", "Lat Pulldown", 5)], removeDays: ["Upper"]))
            let restarted = try kills {
                try MusePlanUpdater.answerRemoval(remove: true, in: store.ctx, memory: store.memory)
            }.beforeSave.restart()
            #expect(restarted.memory.removalQuestion?.days == ["Upper"])
            try MusePlanUpdater.answerRemoval(remove: false, in: restarted.ctx, memory: restarted.memory)
            try restarted.apply()
            #expect(restarted.memory.lastUpdate?.changedDays.map(\.name) == ["Pull"])
            #expect(try restarted.day("Upper").exercises.isEmpty == false)
        }
    }

    /// The second plan of a batch can't be saved. A trigger in the database makes the save fail for real.
    /// The "save failed" line this prints in the test log is expected.
    @Test func failureInTheMiddleOfABatch() throws {
        try withKillableStore { store, url, _ in
            let start = try store.picture()
            try run("CREATE TRIGGER stop BEFORE INSERT ON ZPLANDAY BEGIN INSERT INTO no_such_table VALUES (1); END", at: url)
            let first = try musePlan("a", minute: 1, days: [("Pull", "Lat Pulldown", 5)])
            let second = try musePlan("b", minute: 2, days: [("Arms", "Cable Row", 3)], order: 4)
            #expect(throws: (any Error).self) { try store.apply(first, second) }
            #expect(store.memory.handledReceipts == ["a"])
            #expect(store.memory.lastUpdate?.receipts == ["a"])
            #expect(try store.memory.lastUpdate?.after == store.picture())
            #expect(store.memory.lineIsSeen == false)
            let bad = WaitingPlan(receipt: "bad", receivedAt: .distantPast, json: "{")
            #expect(throws: (any Error).self) { try store.apply(bad, second) }
            #expect(store.memory.problem?.planWasChanged == true)

            // Once seen, the line stays away until there is something new.
            store.memory.lineIsSeen = true
            try store.apply()
            #expect(store.memory.lineIsSeen)
            #expect(store.memory.unfinishedUpdate == nil)

            try run("DROP TRIGGER stop", at: url)
            let retried = try store.picture()
            try store.apply(first, second)
            #expect(store.memory.lastUpdate?.receipts == ["b"])
            #expect(store.memory.lastUpdate?.before == retried)
            #expect(retried != start)
        }
    }

    /// Runs one SQL statement on the store file, beside SwiftData.
    private func run(_ sql: String, at url: URL) throws {
        var database: OpaquePointer?
        defer { sqlite3_close(database) }
        try #require(sqlite3_open(url.path(percentEncoded: false), &database) == SQLITE_OK)
        try #require(sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK)
    }
}
