import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct MuseSyncTests {
    private let container: ModelContainer
    private let ctx: ModelContext
    private let memory: MuseMemory
    private let exporter: MuseExporter
    private let inbox = FakeInbox()
    private let clock = TestClock()
    private let sync: MuseSync

    @MainActor
    private final class TestClock {
        var now = Date(timeIntervalSince1970: 1_780_000_000)
    }

    init() throws {
        container = try WorkoutStore.makeContainer(inMemory: true)
        ctx = ModelContext(container)
        memory = MuseMemory(defaults: InMemoryDefaults())
        memory.isOn = true
        exporter = MuseExporter(modelContainer: container)
        let clock = clock
        sync = MuseSync(exporter: exporter, memory: memory, now: { clock.now })
        sync.transport = inbox
    }

    // MARK: Store

    @discardableResult
    private func addWorkout(_ number: Int, notes: String? = nil) throws -> Workout {
        let exercise = try ctx.fetch(FetchDescriptor<Exercise>()).first ?? makeExercise("Cable Row", in: ctx)
        let workout = logWorkout(
            ctx, exercise: exercise,
            startedAt: Date(timeIntervalSince1970: 1_770_000_000 + Double(number) * 86_400),
            sets: [(0, nil, .normal, 40, 10)])
        workout.notes = notes
        try ctx.save()
        return workout
    }

    /// Whether the inbox holds exactly what a fresh export gives.
    private func expectInboxIsUpToDate(
        _ other: FakeInbox? = nil, sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        let inbox = other ?? inbox
        let checklist = try await exporter.checklist()
        let items = try await exporter.workouts(ids: checklist.workouts.map(\.id))
        let held = await inbox.workouts
        let expected = items.map {
            ($0.id, FakeInbox.Workout(startedAt: $0.startedAt, fingerprint: $0.fingerprint, json: $0.json))
        }
        #expect(held == Dictionary(uniqueKeysWithValues: expected), sourceLocation: sourceLocation)
        for name in SharedDocument.allCases {
            let item = try await exporter.document(name)
            let document = await inbox.documents[name.rawValue]
            #expect(
                document == FakeInbox.Document(fingerprint: item.fingerprint, json: item.json),
                sourceLocation: sourceLocation)
        }
    }

    // MARK: Requests

    private nonisolated static let sync = "/app/sync"
    private nonisolated static let items = "/app/items"
    private nonisolated static let result = "/app/plans/result"

    private struct SentItems: Decodable {
        struct Item: Decodable {
            let id: String?
            let name: String?
        }

        let workouts: [Item]
        let documents: [Item]
    }

    private func sentItems() async throws -> [(sent: SentItems, bytes: Int)] {
        try await inbox.requests.filter { $0.path == Self.items }
            .map { (try JSONDecoder().decode(SentItems.self, from: $0.body), $0.body.count) }
    }

    private func sentResults() async throws -> [PlanResult] {
        try await inbox.requests.filter { $0.path == Self.result }
            .map { try JSONDecoder().decode(PlanResult.self, from: $0.body) }
    }

    /// Lets the calls just started on the main actor run up to where they wait.
    private func settle() async {
        await Task {}.value
    }

    private func plan(_ receipt: String, at receivedAt: String = "2026-12-26T09:30:00.000Z") -> FakeInbox.Plan {
        FakeInbox.Plan(receipt: receipt, receivedAt: receivedAt, json: #"{"version":1}"#)
    }

    // MARK: A normal sync

    @Test func theFirstSyncSendsEverything() async throws {
        try addWorkout(1)
        try addWorkout(2)
        #expect(await sync.sync(.opened))
        #expect(await inbox.paths == [Self.sync, Self.items, Self.sync])
        try await expectInboxIsUpToDate()
        #expect(memory.lastSentAt == clock.now)
        #expect(memory.failingSince == nil)
        #expect(try await memory.lastSentFingerprint == exporter.checklist().overall)
    }

    @Test func openingAlwaysAsksButSendsNothingTwice() async throws {
        try addWorkout(1)
        await sync.sync(.opened)
        clock.now += 100
        #expect(await sync.sync(.opened))
        #expect(await inbox.paths.dropFirst(3) == [Self.sync])
        #expect(memory.lastSentAt == clock.now)
    }

    @Test func aSaveThatChangedNothingSendsNothing() async throws {
        try addWorkout(1)
        await sync.sync(.opened)
        let sent = memory.lastSentAt
        clock.now += 100
        #expect(await sync.sync(.changed))
        #expect(await inbox.requests.count == 3)
        #expect(memory.lastSentAt == sent)
    }

    @Test func aSaveWithAResultToReportIsSynced() async throws {
        await inbox.add(plan("a"))
        await sync.sync(.opened)
        memory.unreported = [PlanResult(receipt: "a", status: .applied)]
        #expect(await sync.sync(.changed))
        #expect(await inbox.paths.dropFirst(3) == [Self.result, Self.sync])
        #expect(memory.unreported.isEmpty)
    }

    @Test func aSaveAfterAFailureIsSyncedEvenWhenNothingDiffers() async throws {
        await sync.sync(.opened)
        await inbox.fail(request: 3, with: .unavailable)
        #expect(await sync.sync(.opened) == false)
        #expect(await sync.sync(.changed))
        #expect(await inbox.requests.count == 5)
        #expect(memory.failingSince == nil)
    }

    @Test func editsDeletesAndAdditionsReachTheInbox() async throws {
        let edited = try addWorkout(1)
        let deleted = try addWorkout(2)
        await sync.sync(.opened)

        edited.notes = "Felt good"
        ctx.delete(deleted)
        try addWorkout(3)
        #expect(await sync.sync(.changed))
        try await expectInboxIsUpToDate()
    }

    @Test func sixtyWorkoutsGoInThreeBatches() async throws {
        for number in 1...60 { try addWorkout(number) }
        #expect(await sync.sync(.opened))
        let batches = try await sentItems()
        #expect(batches.map(\.sent.workouts.count) == [25, 25, 10])
        #expect(batches.flatMap(\.sent.documents).compactMap(\.name).sorted() == ["body", "plan"])
        try await expectInboxIsUpToDate()
    }

    @Test func bigItemsAreSplitByBytes() async throws {
        // Quotes and line breaks take more room in the request than in the text.
        for number in 1...12 { try addWorkout(number, notes: String(repeating: "\"\n", count: 20_000)) }
        #expect(await sync.sync(.opened))
        let batches = try await sentItems()
        #expect(batches.count > 1)
        #expect(batches.allSatisfy { $0.bytes <= 900_000 })
        try await expectInboxIsUpToDate()
    }

    @Test func anItemTooBigToSendIsLeftOutAndTheRestStillGo() async throws {
        try addWorkout(1)
        let big = try addWorkout(2, notes: String(repeating: "a", count: 900_000))
        try addWorkout(3)
        #expect(await sync.sync(.opened) == false)
        #expect(await inbox.paths == [Self.sync, Self.items])
        #expect(await inbox.workouts.count == 2)
        #expect(await inbox.workouts[big.id.uuidString] == nil)
        #expect(await inbox.documents.count == 2)
        #expect(memory.failingSince == clock.now)
        #expect(memory.lastSentFingerprint == nil)
    }

    // MARK: Failures

    /// A first sync with a result to report makes four requests; each in turn fails.
    @Test(arguments: 0..<4)
    func aSyncCutOffAtAnyStepIsRepairedByTheNext(step: Int) async throws {
        try addWorkout(1)
        await inbox.add(plan("a"))
        memory.unreported = [PlanResult(receipt: "a", status: .applied)]
        await inbox.fail(request: step, with: .unavailable)
        let first = clock.now
        #expect(await sync.sync(.opened) == false)
        #expect(await inbox.requests.count == step + 1)
        #expect(memory.failingSince == first)
        #expect(memory.lastSentAt == nil)
        #expect(!memory.keyIsRefused)

        await inbox.fail(request: step + 1, with: .unavailable)
        clock.now += 60
        #expect(await sync.sync(.opened) == false)
        #expect(memory.failingSince == first)

        clock.now += 60
        #expect(await sync.sync(.opened))
        #expect(memory.failingSince == nil)
        #expect(memory.lastSentAt == clock.now)
        #expect(memory.unreported.isEmpty)
        #expect(await inbox.plans.map(\.status) == ["applied"])
        try await expectInboxIsUpToDate()
    }

    @Test func aRefusedKeyIsRememberedUntilASyncSucceeds() async throws {
        await inbox.fail(request: 0, with: .refusedKey)
        #expect(await sync.sync(.opened) == false)
        #expect(memory.keyIsRefused)
        #expect(await sync.sync(.opened))
        #expect(!memory.keyIsRefused)
    }

    @Test(arguments: [
        "", "<html></html>", "[]", "{}", #"{"needWorkouts":[],"needDocuments":[]}"#,
        #"{"needWorkouts":[1],"needDocuments":[],"plans":[]}"#,
        #"{"needWorkouts":[],"needDocuments":[],"plans":[{"receipt":"a","json":"{}"}]}"#,
        #"{"needWorkouts":[],"needDocuments":[],"plans":[{"receipt":"a","receivedAt":"today","json":"{}"}]}"#,
    ])
    func anAnswerOfTheWrongShapeFailsTheSync(reply: String) async {
        await inbox.answer(Self.sync, with: reply)
        #expect(await sync.sync(.opened) == false)
        #expect(await inbox.requests.count == 1)
        #expect(memory.failingSince == clock.now)
        #expect(sync.waitingPlans.isEmpty)
    }

    @Test(arguments: [items, result], ["", "<html></html>", "{}", #"{"ok":false}"#])
    func anUnexpectedReplyToSomethingSentFailsTheSync(path: String, reply: String) async {
        memory.unreported = path == Self.result ? [PlanResult(receipt: "a", status: .applied)] : []
        await inbox.answer(path, with: reply)
        #expect(await sync.sync(.opened) == false)
        #expect(await inbox.paths.last == path)
        #expect(memory.unreported.count == (path == Self.result ? 1 : 0))
    }

    @Test func givesUpAfterTwoRoundsThatStillAskForItems() async throws {
        let workout = try addWorkout(1)
        let id = workout.id.uuidString
        await inbox.answer(Self.sync, with: """
            {"needWorkouts":["\(id)","\(id)","\(UUID().uuidString)","x"],\
            "needDocuments":["plan","plan","photos"],"plans":[]}
            """)
        #expect(await sync.sync(.opened) == false)
        #expect(await inbox.paths == [Self.sync, Self.items, Self.sync])
        // Only what was in the checklist is sent, once each.
        let batches = try await sentItems()
        #expect(batches.first?.sent.workouts.compactMap(\.id) == [id])
        #expect(batches.first?.sent.documents.compactMap(\.name) == ["plan"])
        #expect(memory.failingSince == clock.now)
    }

    @Test func onlyUnknownThingsAskedForSendsNoItems() async {
        await inbox.answer(Self.sync, with: #"{"needWorkouts":["x"],"needDocuments":["photos"],"plans":[]}"#)
        #expect(await sync.sync(.opened) == false)
        #expect(await inbox.paths == [Self.sync, Self.sync])
    }

    // MARK: Something unsent

    private static let day: TimeInterval = 86_400

    /// Fails every request from now on, as without a connection.
    private func goOffline() async {
        let next = await inbox.requests.count
        for request in next..<(next + 50) { await inbox.fail(request: request, with: .unavailable) }
    }

    private func goOnline() async {
        for request in 0..<200 { await inbox.stopFailing(request: request) }
    }

    @Test func offlineForDaysWithNothingToSendIsNoProblem() async throws {
        try addWorkout(1)
        await sync.sync(.opened)
        await goOffline()
        for _ in 1...4 {
            clock.now += Self.day
            #expect(await sync.sync(.opened) == false)
            #expect(memory.sendingProblem(at: clock.now) == nil)
            #expect(memory.shouldRetry)
        }
    }

    @Test func aWorkoutFinishedOfflineIsAProblemAfterADayUntilItIsSent() async throws {
        try addWorkout(1)
        await sync.sync(.opened)
        await goOffline()
        clock.now += 3 * Self.day
        #expect(await sync.sync(.opened) == false)

        // The day counts from the workout, not from when the connection went.
        clock.now += 60
        let finished = clock.now
        try addWorkout(2)
        #expect(await sync.sync(.changed) == false)
        #expect(memory.sendingProblem(at: clock.now) == nil)
        clock.now += Self.day + 60
        #expect(await sync.sync(.opened) == false)
        #expect(memory.sendingProblem(at: clock.now) == .notSent(since: finished))

        await goOnline()
        #expect(await sync.sync(.changed))
        #expect(memory.sendingProblem(at: clock.now + 10 * Self.day) == nil)
        #expect(memory.unsentSince == nil)
        try await expectInboxIsUpToDate()
    }

    @Test func aChangeTakenBackOfflineIsNoProblem() async throws {
        let workout = try addWorkout(1)
        await sync.sync(.opened)
        await goOffline()
        workout.notes = "Typo"
        try ctx.save()
        #expect(await sync.sync(.changed) == false)
        #expect(memory.unsentSince == clock.now)
        workout.notes = nil
        try ctx.save()
        #expect(await sync.sync(.changed) == false)
        #expect(memory.unsentSince == nil)
        #expect(memory.shouldRetry)
    }

    @Test func anUnreportedResultIsSomethingUnsent() async throws {
        await inbox.add(plan("a"))
        await sync.sync(.opened)
        await goOffline()
        memory.unreported = [PlanResult(receipt: "a", status: .unchanged)]
        let since = clock.now
        #expect(await sync.sync(.changed) == false)
        clock.now += Self.day
        #expect(memory.sendingProblem(at: clock.now) == .notSent(since: since))
        await goOnline()
        #expect(await sync.sync(.changed))
        #expect(memory.sendingProblem(at: clock.now) == nil)
    }

    /// Nothing changed on the phone, but the inbox lost its copy and can't be filled again.
    @Test func whatTheInboxLostIsUnsent() async throws {
        try addWorkout(1)
        await sync.sync(.opened)
        await inbox.empty()
        await inbox.fail(request: await inbox.requests.count + 1, with: .unavailable)
        #expect(await sync.sync(.opened) == false)
        #expect(memory.unsentSince == clock.now)
        #expect(await sync.sync(.changed))
        #expect(memory.unsentSince == nil)
        try await expectInboxIsUpToDate()
    }

    /// The older version stored one date for any failure. It still means trying again, but not that something is unsent.
    @Test func theOlderVersionsFailureIsStillRetried() async throws {
        let defaults = InMemoryDefaults()
        defaults.set(try JSONEncoder().encode(clock.now - 5 * Self.day), forKey: "museUnsentSince")
        defaults.set(true, forKey: "museIsOn")
        let memory = MuseMemory(defaults: defaults)
        #expect(memory.failingSince == clock.now - 5 * Self.day)
        #expect(memory.shouldRetry)
        #expect(memory.sendingProblem(at: clock.now) == nil)
    }

    // MARK: Results and plans

    @Test func resultsGoOutInOrderBeforeTheChecklist() async throws {
        await inbox.add(plan("a"))
        let results = [
            PlanResult(receipt: "a", status: .applied),
            PlanResult(receipt: "gone", status: .rejected, detail: "Too old"),   // the inbox answers 404
            PlanResult(receipt: "a", status: .undone),
        ]
        memory.unreported = results
        #expect(await sync.sync(.opened))
        #expect(try await sentResults() == results)
        #expect(await inbox.paths.prefix(4) == [Self.result, Self.result, Self.result, Self.sync])
        #expect(await inbox.plans.map(\.status) == ["undone"])
        #expect(memory.unreported.isEmpty)
    }

    @Test func aResultThatFailedGoesOutNextTime() async throws {
        await inbox.add(plan("a"))
        let results = [PlanResult(receipt: "a", status: .applied), PlanResult(receipt: "a", status: .undone)]
        memory.unreported = results
        await inbox.fail(request: 1, with: .unavailable)
        #expect(await sync.sync(.opened) == false)
        #expect(memory.unreported == [results[1]])
        #expect(await sync.sync(.opened))
        #expect(await inbox.paths.dropFirst(2).prefix(2) == [Self.result, Self.sync])
        #expect(await inbox.plans.map(\.status) == ["undone"])
        #expect(memory.unreported.isEmpty)
    }

    @Test func aResultAddedDuringARequestIsKeptAndSent() async throws {
        await inbox.add(plan("a"))
        let applied = PlanResult(receipt: "a", status: .applied)
        let undone = PlanResult(receipt: "a", status: .undone)
        memory.unreported = [applied]
        await inbox.hold(request: 0)
        let run = Task { await sync.sync(.opened) }
        await inbox.arrival(of: 0)
        memory.unreported.append(undone)
        await inbox.release(request: 0)
        #expect(await run.value)
        #expect(try await sentResults() == [applied, undone])
        #expect(memory.unreported.isEmpty)
    }

    @Test func waitingPlansLeaveOutHandledOnes() async throws {
        await inbox.add(plan("old", at: "2026-12-26T09:30:00.000Z"))
        await inbox.add(plan("new", at: "2026-12-26T09:31:00Z"))
        await inbox.add(plan("later", at: "2026-12-26T09:32:00.500Z"))
        memory.handledReceipts = ["old"]
        #expect(await sync.sync(.opened))
        let first = try Date("2026-12-26T09:31:00Z", strategy: .iso8601)
        #expect(sync.waitingPlans.map(\.receipt) == ["new", "later"])
        #expect(sync.waitingPlans.map(\.receivedAt) == [first, first + 60.5])
        #expect(sync.waitingPlans.first?.json == #"{"version":1}"#)

        memory.handledReceipts.append("new")
        #expect(sync.waitingPlans.map(\.receipt) == ["later"])
    }

    // MARK: Off

    @Test func whatIsKnownAboutSyncingIsStored() {
        let defaults = InMemoryDefaults()
        let memory = MuseMemory(defaults: defaults)
        #expect(!memory.isOn && !memory.keyIsRefused)
        #expect(memory.lastSentAt == nil && memory.failingSince == nil && memory.lastSentFingerprint == nil)

        memory.isOn = true
        memory.keyIsRefused = true
        memory.lastSentAt = clock.now
        memory.failingSince = clock.now + 60
        memory.unsentSince = clock.now + 90
        memory.lastSentFingerprint = "abc"
        memory.isOn = false

        let again = MuseMemory(defaults: defaults)
        #expect(!again.isOn && again.keyIsRefused)
        #expect(again.lastSentAt == clock.now && again.failingSince == clock.now + 60)
        #expect(again.unsentSince == clock.now + 90)
        #expect(again.lastSentFingerprint == "abc")
    }

    @Test(arguments: [MuseSync.Reason.opened, .changed])
    func switchedOffMakesNoRequest(reason: MuseSync.Reason) async {
        memory.isOn = false
        memory.unreported = [PlanResult(receipt: "a", status: .applied)]
        #expect(await sync.sync(reason))
        #expect(await inbox.requests.isEmpty)
        #expect(memory.failingSince == nil)
        #expect(memory.unreported.count == 1)
    }

    @Test func noTransportMakesNoRequest() async {
        sync.transport = nil
        #expect(await sync.sync(.opened))
        #expect(await inbox.requests.isEmpty)
        #expect(memory.failingSince == nil)
    }

    /// The four requests of a first sync with a result to report.
    @Test(arguments: 0..<4)
    func switchingOffDuringARequestStopsThere(step: Int) async throws {
        try addWorkout(1)
        await inbox.add(plan("a"))
        memory.unreported = [PlanResult(receipt: "a", status: .applied)]
        await inbox.hold(request: step)
        let run = Task { await sync.sync(.opened) }
        await inbox.arrival(of: step)
        memory.isOn = false
        await inbox.release(request: step)
        #expect(await run.value)
        #expect(await inbox.requests.count == step + 1)
        #expect(memory.failingSince == nil)
        #expect(memory.unreported.isEmpty)
    }

    @Test func removingTheTransportDuringARequestStopsThere() async throws {
        try addWorkout(1)
        await inbox.hold(request: 0)
        let run = Task { await sync.sync(.opened) }
        await inbox.arrival(of: 0)
        sync.transport = nil
        await inbox.release(request: 0)
        #expect(await run.value)
        #expect(await inbox.requests.count == 1)
    }

    // MARK: Overlapping

    /// During each request of a first sync, the plan changes and a sync is asked for.
    @Test(arguments: 0..<3)
    func aChangeDuringASyncCausesExactlyOneMore(step: Int) async throws {
        try addWorkout(1)
        await inbox.hold(request: step)
        let first = Task { await sync.sync(.opened) }
        await inbox.arrival(of: step)
        try addWorkout(2)
        let second = Task { await sync.sync(.changed) }
        let third = Task { await sync.sync(.changed) }
        await settle()
        #expect(await inbox.requests.count == step + 1)
        await inbox.release(request: step)
        // A change the first one couldn't send before its last check fails it.
        #expect(await first.value == (step == 2))
        #expect(await second.value)
        #expect(await third.value)
        try await expectInboxIsUpToDate()
        let oneSync = [Self.sync, Self.items, Self.sync]
        #expect(await inbox.paths == oneSync + oneSync)
        #expect(memory.failingSince == nil)
    }

    @Test func fiveCallsAtOnceMakeAtMostTwoSyncs() async {
        await sync.sync(.opened)
        let before = await inbox.requests.count
        await inbox.hold(request: before)
        let runs = (0..<5).map { _ in Task { await sync.sync(.opened) } }
        await inbox.arrival(of: before)
        let late = (0..<5).map { _ in Task { await sync.sync(.opened) } }
        await settle()
        await inbox.release(request: before)
        for run in runs + late { #expect(await run.value) }
        // With nothing to send, each sync is one request.
        #expect(await inbox.requests.count == before + 2)
    }

    @Test func aWaitingOpenIsNotWeakenedByASave() async {
        await sync.sync(.opened)
        let before = await inbox.requests.count
        await inbox.hold(request: before)
        let first = Task { await sync.sync(.opened) }
        await inbox.arrival(of: before)
        let opened = Task { await sync.sync(.opened) }
        let changed = Task { await sync.sync(.changed) }
        await settle()
        await inbox.release(request: before)
        for run in [first, opened, changed] { #expect(await run.value) }
        #expect(await inbox.requests.count == before + 2)
    }

    // MARK: A caller that is cancelled

    @Test func cancellingTheCallerDoesNotCancelTheSync() async throws {
        try addWorkout(1)
        await inbox.hold(request: 0)
        let run = Task { await sync.sync(.opened) }
        await inbox.arrival(of: 0)
        run.cancel()
        await inbox.release(request: 0)
        #expect(await run.value)
        try await expectInboxIsUpToDate()
        #expect(memory.failingSince == nil)
    }

    /// The call that joins must not be lost with the one that was cancelled while both waited.
    @Test func aCancelledCallerDoesNotSpoilTheSyncOthersShare() async throws {
        await inbox.hold(request: 0)
        let first = Task { await sync.sync(.opened) }
        await inbox.arrival(of: 0)
        let cancelled = Task { await sync.sync(.changed) }
        await settle()
        cancelled.cancel()
        try addWorkout(1)
        let joining = Task { await sync.sync(.opened) }
        await settle()
        await inbox.release(request: 0)
        _ = await first.value
        #expect(await joining.value)
        #expect(await cancelled.value)
        try await expectInboxIsUpToDate()
        #expect(memory.failingSince == nil)
    }

    // MARK: Off or replaced while a request is being encoded

    enum Interruption: CaseIterable {
        case switchedOff, replaced
    }

    @Test(arguments: Interruption.allCases)
    func nothingStartsAfterSwitchingOffOrReplacingTheTransport(interruption: Interruption) async {
        let other = FakeInbox()
        let sync = sync
        let memory = memory
        let succeeded = await InboxClient.$onEncode.withValue({
            await MainActor.run {
                if interruption == .switchedOff { memory.isOn = false } else { sync.transport = other }
            }
        }, operation: { await sync.sync(.opened) })
        #expect(succeeded)
        #expect(await inbox.requests.isEmpty)
        #expect(await other.requests.isEmpty)
        #expect(memory.failingSince == nil)
    }

    // MARK: Answers that are lost

    /// The requests of a first sync with a result to report: result, checklist, items, checklist.
    @Test(arguments: 0..<4)
    func anAnswerLostAfterTheInboxActedIsRepairedByTheNextSync(step: Int) async throws {
        try addWorkout(1)
        await inbox.add(plan("a"))
        memory.unreported = [PlanResult(receipt: "a", status: .applied)]
        await inbox.loseAnswer(to: step)
        #expect(await sync.sync(.opened) == false)
        #expect(memory.failingSince == clock.now)
        #expect(memory.lastSentFingerprint == nil)
        #expect(memory.unreported.count == (step == 0 ? 1 : 0))

        #expect(await sync.sync(.changed))
        #expect(memory.failingSince == nil)
        #expect(memory.unreported.isEmpty)
        #expect(await inbox.plans.map(\.status) == ["applied"])
        try await expectInboxIsUpToDate()
        // What the inbox had already stored isn't sent again.
        #expect(await inbox.paths.filter { $0 == Self.items }.count == 1)
    }

    @Test func anEmptiedInboxIsFilledAgain() async throws {
        try addWorkout(1)
        await sync.sync(.opened)
        await inbox.empty()
        #expect(await sync.sync(.opened))
        try await expectInboxIsUpToDate()
    }

    // MARK: A new transport

    /// Each request of a first sync with a result to report, answered late in each way.
    @Test(arguments: 0..<4, [nil, InboxError.refusedKey, .notFound, .unavailable])
    func aSyncStopsAndStoresNothingOnceItsTransportIsReplaced(step: Int, error: InboxError?) async throws {
        try addWorkout(1)
        await inbox.add(plan("a"))
        await inbox.add(plan("waiting"))
        let result = PlanResult(receipt: "a", status: .applied)
        memory.unreported = [result]
        if let error { await inbox.fail(request: step, with: error) }
        await inbox.hold(request: step)
        let old = Task { await sync.sync(.opened) }
        await inbox.arrival(of: step)

        let other = FakeInbox()
        sync.transport = other
        let waiting = sync.waitingPlans
        let unreported = memory.unreported
        await inbox.release(request: step)
        #expect(await old.value)
        #expect(await inbox.requests.count == step + 1)
        #expect(await other.requests.isEmpty)
        #expect(memory.unreported == unreported)
        #expect(sync.waitingPlans == waiting)
        #expect(memory.lastSentAt == nil)
        #expect(memory.lastSentFingerprint == nil)
        #expect(memory.failingSince == nil)
        #expect(!memory.keyIsRefused)

        #expect(await sync.sync(.changed))
        try await expectInboxIsUpToDate(other)
    }

    @Test func theSyncAskedForMeanwhileUsesTheNewTransport() async throws {
        try addWorkout(1)
        await inbox.fail(request: 0, with: .refusedKey)
        await inbox.hold(request: 0)
        let old = Task { await sync.sync(.opened) }
        await inbox.arrival(of: 0)
        let other = FakeInbox()
        sync.transport = other
        let new = Task { await sync.sync(.opened) }
        await settle()
        await inbox.release(request: 0)
        #expect(await old.value)
        #expect(await new.value)
        #expect(await inbox.requests.count == 1)
        try await expectInboxIsUpToDate(other)
        #expect(!memory.keyIsRefused)
    }
}
