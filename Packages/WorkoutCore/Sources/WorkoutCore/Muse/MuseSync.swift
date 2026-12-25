import Foundation
import Observation

/// Keeps the inbox a mirror of what is on the phone, and fetches the plans waiting there.
/// The caller decides when; failures are silent and the next sync repairs them.
///
/// One sync runs at a time. A call made while one is running waits for one more after it, which all the calls
/// made meanwhile share.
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

    /// Nil while the connector isn't set up. It is looked up again before every request.
    public var transport: (any InboxTransport)?

    /// The plans in the inbox's last answer.
    private var received: [WaitingPlan] = []
    /// Those of them that weren't handled yet, oldest first.
    public var waitingPlans: [WaitingPlan] {
        let handled = Set(memory.handledReceipts)
        return received.filter { !handled.contains($0.receipt) }
    }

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

    /// Returns false when it failed. Cancelling the task that called fails the sync it waits for.
    @discardableResult
    public func sync(_ reason: Reason) async -> Bool {
        let run = nextRun(reason)
        return await withTaskCancellationHandler {
            await run.value
        } onCancel: {
            run.cancel()
        }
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

    // MARK: One sync

    /// Thrown instead of a request when the connector is off.
    private struct SwitchedOff: Error {}
    /// The inbox still lacks something.
    private struct StillIncomplete: Error {}

    private func attempt(_ reason: Reason) async -> Bool {
        do {
            _ = try client()
            try await exchange(reason)
            return true
        } catch is SwitchedOff {
            return true
        } catch {
            if error as? InboxError == .refusedKey { memory.keyIsRefused = true }
            if memory.unsentSince == nil { memory.unsentSince = now() }
            return false
        }
    }

    /// Asked for again before every request, so that switching off or cancelling stops the next one.
    private func client() throws -> InboxClient {
        guard memory.isOn, let transport else { throw SwitchedOff() }
        try Task.checkCancellation()
        return InboxClient(transport: transport)
    }

    /// Sends the results, then the checklist, then what the inbox asks for, and checks that it has it all.
    private func exchange(_ reason: Reason) async throws {
        let hadResults = !memory.unreported.isEmpty
        try await sendResults()

        var checklist = try await exporter.checklist()
        if reason == .changed, !hadResults, memory.unsentSince == nil,
           checklist.overall == memory.lastSentFingerprint {
            return
        }
        for round in 1...2 {
            if round == 2 {
                _ = try client()   // a checklist takes a while: none for a request that won't be made
                checklist = try await exporter.checklist()
            }
            let answer = try await client().sync(checklist)
            received = answer.plans
            if answer.needsNothing {
                memory.lastSentFingerprint = checklist.overall
                memory.lastSentAt = now()
                memory.unsentSince = nil
                memory.keyIsRefused = false
                return
            }
            if round == 1 { try await send(answer, of: checklist) }
        }
        throw StillIncomplete()
    }

    private func sendResults() async throws {
        while let result = memory.unreported.first {
            do {
                try await client().report(result)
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
    private func send(_ answer: InboxClient.Answer, of checklist: ShareChecklist) async throws {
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
            for request in packed.requests {
                try await client().store(request)
            }
            leftOut = leftOut || packed.leftOut
            documents = []
            start += InboxClient.maxWorkouts
        } while start < ids.count

        // The inbox would only ask for it again, so no second round.
        if leftOut { throw StillIncomplete() }
    }
}
