import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

/// Connecting to an inbox, and going back to the earlier one when that fails.
@MainActor
struct MuseConnectTests {
    private struct SaveFailed: Error {}

    private let container: ModelContainer
    private let memory = MuseMemory(defaults: InMemoryDefaults())
    private let sync: MuseSync
    private let earlier = FakeInbox()
    private let new = FakeInbox()
    private let now = Date(timeIntervalSince1970: 1_780_000_000)

    init() throws {
        container = try WorkoutStore.makeContainer(inMemory: true)
        let now = now
        sync = MuseSync(exporter: MuseExporter(modelContainer: container), memory: memory, now: { now })
        let ctx = ModelContext(container)
        logWorkout(
            ctx, exercise: makeExercise("Cable Row", in: ctx), startedAt: now - 86_400,
            sets: [(0, nil, .normal, 40, 10)])
        try ctx.save()
    }

    private func plan(_ receipt: String) -> FakeInbox.Plan {
        FakeInbox.Plan(receipt: receipt, receivedAt: "2026-12-26T09:30:00.000Z", json: #"{"version":1}"#)
    }

    /// Connected to `earlier`, with a plan of its own waiting.
    private func connectToEarlier() async {
        await earlier.add(plan("earlier"))
        sync.transport = earlier
        memory.wasConnected = true
        sync.setOn(true)
        await sync.sync(.opened)
    }

    /// Everything a failed attempt must leave as it was.
    private struct Remembered: Equatable {
        let isOn, wasConnected, keyIsRefused: Bool
        let lastSentAt, failingSince, unsentSince: Date?
        let lastSentFingerprint: String?
        let unreported: [PlanResult]

        @MainActor init(_ memory: MuseMemory) {
            isOn = memory.isOn
            wasConnected = memory.wasConnected
            keyIsRefused = memory.keyIsRefused
            lastSentAt = memory.lastSentAt
            failingSince = memory.failingSince
            unsentSince = memory.unsentSince
            lastSentFingerprint = memory.lastSentFingerprint
            unreported = memory.unreported
        }
    }

    // MARK: Waiting plans

    @Test func aPlanFromTheEarlierInboxIsNoLongerWaitingAfterSwitching() async {
        await connectToEarlier()
        #expect(sync.waitingPlans.map(\.receipt) == ["earlier"])
        sync.transport = new
        #expect(sync.waitingPlans.isEmpty)
        await sync.sync(.opened)
        #expect(sync.waitingPlans.isEmpty)
    }

    @Test func removingTheTransportEmptiesTheWaitingPlans() async {
        await connectToEarlier()
        sync.transport = nil
        #expect(sync.waitingPlans.isEmpty)
    }

    // MARK: Succeeding

    @Test func connectingSendsEverythingThenSaves() async {
        await new.add(plan("new"))
        var saves = 0
        #expect(await sync.connect(to: new) { saves += 1 } == nil)
        #expect(saves == 1)
        #expect(memory.isOn)
        #expect(memory.wasConnected)
        #expect(memory.lastSentAt == now)
        #expect(await new.workouts.count == 1)
        #expect(sync.waitingPlans.map(\.receipt) == ["new"])
        #expect(!sync.isConnecting)
    }

    @Test func connectingToAnotherInboxLeavesTheEarlierOneAlone() async {
        await connectToEarlier()
        memory.keyIsRefused = true
        let requests = await earlier.requests.count
        #expect(await sync.connect(to: new) {} == nil)
        #expect(await earlier.requests.count == requests)
        #expect(await new.workouts.count == 1)
        #expect(!memory.keyIsRefused)
        #expect(sync.waitingPlans.isEmpty)
    }

    // MARK: Failing

    @Test(arguments: [
        (InboxError.refusedKey, SendingProblem.keyRefused),
        (.notFound, .notSent(since: Date(timeIntervalSince1970: 1_780_000_000))),
        (.unavailable, .notSent(since: Date(timeIntervalSince1970: 1_780_000_000))),
    ])
    func aFirstConnectionThatFailsLeavesNothing(error: InboxError, problem: SendingProblem) async {
        let before = Remembered(memory)
        await new.fail(request: 0, with: error)
        #expect(await sync.connect(to: new) { Issue.record("saved") } == problem)
        #expect(sync.transport == nil)
        #expect(Remembered(memory) == before)
    }

    /// The requests of a connection with a result to report: result, checklist, items, checklist.
    @Test(arguments: 0..<4, [InboxError.refusedKey, .notFound, .unavailable])
    func aConnectionThatFailsPutsTheEarlierOneBack(step: Int, error: InboxError) async {
        await connectToEarlier()
        memory.unreported = [PlanResult(receipt: "earlier", status: .applied)]
        memory.failingSince = now - 500
        memory.unsentSince = now - 400
        let before = Remembered(memory)
        // A result answered with 404 is dropped, so that alone isn't a failure: the next request fails too.
        await new.fail(request: step, with: error)
        await new.fail(request: step + 1, with: error)
        #expect(await sync.connect(to: new) { Issue.record("saved") } != nil)
        #expect(Remembered(memory) == before)
        #expect(sync.waitingPlans.isEmpty)

        let requests = await new.requests.count
        #expect(await sync.sync(.opened))
        #expect(await new.requests.count == requests)
        #expect(await earlier.plans.map(\.status) == ["applied"])
    }

    @Test func anAddressThatCannotBeSavedIsNotUsed() async {
        await connectToEarlier()
        let before = Remembered(memory)
        #expect(await sync.connect(to: new) { throw SaveFailed() } == .addressNotSaved)
        #expect(Remembered(memory) == before)
        await sync.sync(.opened)
        #expect(sync.waitingPlans.map(\.receipt) == ["earlier"])
    }

    @Test func aResultAddedWhileConnectingIsKeptWhenItFails() async {
        await connectToEarlier()
        let first = PlanResult(receipt: "earlier", status: .applied)
        let second = PlanResult(receipt: "earlier", status: .undone)
        memory.unreported = [first]
        await new.fail(request: 1, with: .unavailable)
        await new.hold(request: 1)
        let connecting = Task { await sync.connect(to: new) {} }
        await new.arrival(of: 1)
        #expect(memory.unreported.isEmpty)
        memory.unreported = [second]
        await new.release(request: 1)
        #expect(await connecting.value != nil)
        #expect(memory.unreported == [first, second])
    }

    // MARK: While connecting

    /// If the app is closed while connecting, sharing must not turn out to be on at the next launch.
    @Test func sharingIsOnlySwitchedOnOnceConnected() async {
        await new.hold(request: 0)
        let connecting = Task { await sync.connect(to: new) {} }
        await new.arrival(of: 0)
        #expect(sync.isConnecting)
        #expect(!memory.isOn)
        #expect(!memory.wasConnected)
        await new.release(request: 0)
        #expect(await connecting.value == nil)
        #expect(memory.isOn)
    }

    @Test func switchingOffWhileConnectingStopsIt() async {
        await connectToEarlier()
        await new.hold(request: 0)
        let connecting = Task { await sync.connect(to: new) { Issue.record("saved") } }
        await new.arrival(of: 0)
        sync.setOn(false)
        await new.release(request: 0)
        #expect(await connecting.value != nil)
        #expect(await new.requests.count == 1)
        #expect(!memory.isOn)
    }

    @Test func aSecondConnectionIsRefusedMeanwhile() async {
        await new.hold(request: 0)
        let connecting = Task { await sync.connect(to: new) {} }
        await new.arrival(of: 0)
        #expect(await sync.connect(to: earlier) { Issue.record("saved") } != nil)
        #expect(await earlier.requests.isEmpty)
        await new.release(request: 0)
        #expect(await connecting.value == nil)
    }
}
