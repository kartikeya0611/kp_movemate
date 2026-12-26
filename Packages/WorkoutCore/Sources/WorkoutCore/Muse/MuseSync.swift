import Foundation
import Observation

/// Keeps the inbox a mirror of what is on the phone, and fetches the plans waiting there.
/// The caller decides when; failures are silent and the next sync repairs them.
///
/// One sync runs at a time. A call made while one is running waits for one more after it, which all the calls
/// made meanwhile share. A sync isn't cancelled by its caller: it always runs to its end, as others may be
/// waiting for it. Switching off stops its next request, and a request iOS cuts off fails like any other.
///
/// A sync belongs to the transport it started with. Once that is replaced or removed, it makes no further
/// request and nothing more of it is stored, as it may be about another inbox or key.
@Observable @MainActor
public final class MuseSync {
    public enum Reason: Sendable {
        /// The app was opened, or the connector switched on: ask the inbox, as a plan may be waiting.
        case opened
        /// Something was saved: ask only if there is something to send.
        case changed
    }

    private let exporter: MuseExporter
    private let memory: MuseMemory
    private let now: () -> Date

    /// Nil while the connector isn't set up. Setting it abandons the sync that is running, and empties
    /// `waitingPlans`: they belong to the inbox they came from.
    public var transport: (any InboxTransport)? {
        didSet {
            transportNumber += 1
            received = []
        }
    }
    /// Goes up whenever `transport` is set, to tell whether a sync's transport is still the current one.
    private var transportNumber = 0

    /// True while `connect` tries an inbox.
    public private(set) var isConnecting = false
    /// Whether the user switched off since `connect` began.
    private var wasSwitchedOff = false

    /// The plans in the inbox's last answer.
    private var received: [WaitingPlan] = []
    /// Those of them that weren't handled yet, oldest first.
    public var waitingPlans: [WaitingPlan] {
        let handled = Set(memory.handledReceipts)
        return received.filter { !handled.contains($0.receipt) }
    }

    /// `ShareChecklist.overall` of the newest checklist of the sync that is running. Nil until it has one.
    private var phoneFingerprint: String?

    /// The newest sync that has started.
    private var running: Task<Bool, Never>?
    /// The sync that starts when `running` is done, and why.
    private var queued: Task<Bool, Never>?
    private var queuedReason = Reason.changed

    public init(exporter: MuseExporter, memory: MuseMemory, now: @escaping () -> Date = { .now }) {
        self.exporter = exporter
        self.memory = memory
        self.now = now
    }

    /// Returns false when it failed. A sync that was switched off or lost its transport didn't fail.
    @discardableResult
    public func sync(_ reason: Reason) async -> Bool {
        await nextRun(reason).value
    }

    /// The sync that hasn't started yet, which therefore sees everything saved so far.
    private func nextRun(_ reason: Reason) -> Task<Bool, Never> {
        if let queued {
            if reason == .opened { queuedReason = .opened }
            return queued
        }
        queuedReason = reason
        let previous = running
        let run = Task {
            _ = await previous?.value
            running = queued
            queued = nil
            return await attempt(queuedReason)
        }
        queued = run
        return run
    }

    // MARK: Connecting

    /// Switches sharing on or off. Off also stops a connection being tried. Doesn't sync by itself.
    public func setOn(_ on: Bool) {
        memory.isOn = on
        wasSwitchedOff = !on
    }

    /// Tries an inbox or a new key with a complete sync, and uses it from then on if that worked.
    /// `save` keeps its address and is only called then. Sharing is then on, unless it was switched off meanwhile.
    ///
    /// Returns why it failed, or nil. After a failure everything is as it was, except that the earlier inbox's
    /// running sync was abandoned and its waiting plans must be fetched again: sync once more.
    public func connect(to candidate: any InboxTransport, save: () throws -> Void) async -> SendingProblem? {
        guard !isConnecting else { return .notSent(since: now()) }
        isConnecting = true
        wasSwitchedOff = false
        defer { isConnecting = false }

        let earlier = Earlier(transport: transport, memory: memory)
        transport = candidate
        memory.keyIsRefused = false
        memory.lastSentFingerprint = nil
        await sync(.opened)

        // `sync` also returns true when it was stopped. Only a completed one stores a fingerprint.
        guard memory.lastSentFingerprint != nil else {
            let problem: SendingProblem = memory.keyIsRefused ? .keyRefused : .notSent(since: now())
            goBack(to: earlier)
            return problem
        }
        do {
            try save()
        } catch {
            goBack(to: earlier)
            return .addressNotSaved
        }
        memory.wasConnected = true
        if !wasSwitchedOff { memory.isOn = true }
        return nil
    }

    /// What `connect` replaces, to put back when it fails.
    private struct Earlier {
        let transport: (any InboxTransport)?
        let keyIsRefused: Bool
        let lastSentFingerprint: String?
        let lastSentAt: Date?
        let failingSince: Date?
        let unsentSince: Date?
        let unreported: [PlanResult]

        @MainActor
        init(transport: (any InboxTransport)?, memory: MuseMemory) {
            self.transport = transport
            keyIsRefused = memory.keyIsRefused
            lastSentFingerprint = memory.lastSentFingerprint
            lastSentAt = memory.lastSentAt
            failingSince = memory.failingSince
            unsentSince = memory.unsentSince
            unreported = memory.unreported
        }
    }

    private func goBack(to earlier: Earlier) {
        transport = earlier.transport
        memory.keyIsRefused = earlier.keyIsRefused
        memory.lastSentFingerprint = earlier.lastSentFingerprint
        memory.lastSentAt = earlier.lastSentAt
        memory.failingSince = earlier.failingSince
        memory.unsentSince = earlier.unsentSince
        // The other inbox may have taken results meant for this one, and new ones may have been added.
        let added = memory.unreported.filter { !earlier.unreported.contains($0) }
        memory.unreported = earlier.unreported + added
    }

    // MARK: One sync

    /// Thrown to end a sync early: the connector is off, or its transport is no longer the current one.
    private struct Stopped: Error {}
    /// The inbox still lacks something.
    private struct StillIncomplete: Error {}

    private func attempt(_ reason: Reason) async -> Bool {
        let number = transportNumber
        phoneFingerprint = nil
        do {
            _ = try transport(for: number)
            try await exchange(reason, number)
            return true
        } catch is Stopped {
            return true
        } catch {
            guard number == transportNumber else { return true }
            if error as? InboxError == .refusedKey { memory.keyIsRefused = true }
            noteFailure()
            return false
        }
    }

    /// Remembers that syncing fails, and since when something is unsent. A change made without a connection
    /// becomes known here: saving it starts a sync, which reads the store before its request fails.
    private func noteFailure() {
        if memory.failingSince == nil { memory.failingSince = now() }
        if !memory.unreported.isEmpty || (phoneFingerprint != nil && phoneFingerprint != memory.lastSentFingerprint) {
            if memory.unsentSince == nil { memory.unsentSince = now() }
        } else if phoneFingerprint != nil {
            memory.unsentSince = nil   // nothing was changed, or it was changed back
        }
    }

    /// The transport of the sync that started with `number`, if it may still make a request.
    private func transport(for number: Int) throws -> any InboxTransport {
        let mayShare = memory.isOn || (isConnecting && !wasSwitchedOff)
        guard mayShare, number == transportNumber, let transport else { throw Stopped() }
        return transport
    }

    /// Makes one request and reads its answer. Whether it may is checked last, directly before it starts.
    /// Neither an answer nor an error gets further when the transport was replaced meanwhile.
    private func request<Answer: Sendable>(
        _ path: String, _ body: Data, _ number: Int, read: (Data) async throws -> Answer
    ) async throws -> Answer {
        let transport = try transport(for: number)
        do {
            let answer = try await read(try await transport.post(path, body: body))
            guard number == transportNumber else { throw Stopped() }
            return answer
        } catch {
            guard number == transportNumber else { throw Stopped() }
            throw error
        }
    }

    /// Sends the results, then the checklist, then what the inbox asks for, and checks that it has it all.
    private func exchange(_ reason: Reason, _ number: Int) async throws {
        let hadResults = !memory.unreported.isEmpty
        try await sendResults(number)

        var checklist = try await exporter.checklist()
        phoneFingerprint = checklist.overall
        if reason == .changed, !hadResults, memory.failingSince == nil,
           phoneFingerprint == memory.lastSentFingerprint {
            return
        }
        for round in 1...2 {
            if round == 2 {
                _ = try transport(for: number)   // a checklist takes a while: none for a request that won't be made
                checklist = try await exporter.checklist()
                phoneFingerprint = checklist.overall
            }
            let body = try await InboxClient.syncRequest(checklist)
            let answer = try await request("/app/sync", body, number, read: InboxClient.answer)
            received = answer.plans
            if answer.needsNothing {
                memory.lastSentFingerprint = phoneFingerprint
                memory.lastSentAt = now()
                memory.failingSince = nil
                memory.unsentSince = nil
                memory.keyIsRefused = false
                return
            }
            // It lacks something, so it isn't up to date any more, even if nothing changed here since.
            memory.lastSentFingerprint = nil
            if round == 1 { try await send(answer, of: checklist, number) }
        }
        throw StillIncomplete()
    }

    private func sendResults(_ number: Int) async throws {
        while let result = memory.unreported.first {
            do {
                let body = try await InboxClient.resultRequest(result)
                try await request("/app/plans/result", body, number, read: InboxClient.checkAccepted)
            } catch InboxError.notFound {
                // The inbox no longer has the plan, so there is nothing to tell it.
            }
            // Read again: more may have been added during the request.
            var unreported = memory.unreported
            if let index = unreported.firstIndex(of: result) { unreported.remove(at: index) }
            memory.unreported = unreported
        }
    }

    /// Sends what was asked for, as far as it is in the checklist. Fails after the rest if an item is too big.
    private func send(_ answer: InboxClient.Answer, of checklist: ShareChecklist, _ number: Int) async throws {
        let wanted = Set(answer.needWorkouts)
        let ids = checklist.workouts.map(\.id).filter(wanted.contains)
        var documents: [SharedItem] = []
        for name in SharedDocument.allCases where answer.needDocuments.contains(name.rawValue) {
            documents.append(try await exporter.document(name))
        }

        var leftOut = false
        var start = 0
        // At least once, for documents without workouts.
        repeat {
            let slice = Array(ids.dropFirst(start).prefix(InboxClient.maxWorkouts))
            let packed = try await InboxClient.itemRequests(
                workouts: try await exporter.workouts(ids: slice), documents: documents)
            for body in packed.requests {
                try await request("/app/items", body, number, read: InboxClient.checkStored)
            }
            leftOut = leftOut || packed.leftOut
            documents = []
            start += InboxClient.maxWorkouts
        } while start < ids.count

        // The inbox would only ask for it again, so no second round.
        if leftOut { throw StillIncomplete() }
    }
}
