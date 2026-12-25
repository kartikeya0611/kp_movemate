import Foundation

/// Why a request to the inbox failed.
public enum InboxError: Error, Equatable {
    /// 401: the inbox doesn't accept the key.
    case refusedKey
    /// 404.
    case notFound
    /// Everything else, such as no network.
    case unavailable
}

/// Sends one request to the app's door of the inbox and returns what it answered.
public protocol InboxTransport: Sendable {
    func post(_ path: String, body: Data) async throws(InboxError) -> Data
}

/// The wire format of the app's door (`/app/*` in `inbox/worker.js`). What the inbox answers is untrusted:
/// anything of another shape is thrown as an error.
struct InboxClient: Sendable {
    /// The most workouts in one request, and the most bytes. The inbox refuses more than 25 and 1,000,000.
    static let maxWorkouts = 25
    static let maxRequestBytes = 900_000

    let transport: any InboxTransport

    /// The inbox's answer to the checklist: what it lacks, and the plans waiting for the phone.
    struct Answer: Sendable {
        let needWorkouts: [String]
        let needDocuments: [String]
        /// Oldest first.
        let plans: [WaitingPlan]

        var needsNothing: Bool { needWorkouts.isEmpty && needDocuments.isEmpty }
    }

    @concurrent
    func sync(_ checklist: ShareChecklist) async throws -> Answer {
        let body = SyncBody(
            workouts: checklist.workouts,
            documents: [
                SharedDocument.plan.rawValue: checklist.planFingerprint,
                SharedDocument.body.rawValue: checklist.bodyFingerprint,
            ])
        let data = try await transport.post("/app/sync", body: try Self.encode(body))
        let reply = try JSONDecoder().decode(SyncReply.self, from: data)
        let plans = try reply.plans.map {
            WaitingPlan(receipt: $0.receipt, receivedAt: try Self.date($0.receivedAt), json: $0.json)
        }
        return Answer(needWorkouts: reply.needWorkouts, needDocuments: reply.needDocuments, plans: plans)
    }

    /// Sends a request made by `itemRequests`.
    @concurrent
    func store(_ request: Data) async throws {
        let data = try await transport.post("/app/items", body: request)
        _ = try JSONDecoder().decode(StoredReply.self, from: data)
    }

    @concurrent
    func report(_ result: PlanResult) async throws {
        let data = try await transport.post("/app/plans/result", body: try Self.encode(result))
        guard try JSONDecoder().decode(ResultReply.self, from: data).ok else { throw WrongAnswer() }
    }

    /// Packs at most `maxWorkouts` workouts and the documents into as few requests as the byte limit allows.
    /// An item too big for a request of its own is left out, and `leftOut` says so.
    @concurrent
    static func itemRequests(
        workouts: [SharedItem], documents: [SharedItem]
    ) async throws -> (requests: [Data], leftOut: Bool) {
        let emptySize = try encode(ItemsBody()).count
        var requests: [Data] = []
        var leftOut = false
        var body = ItemsBody()
        var size = emptySize

        /// Makes room for an item of `item` bytes, and says whether it can be sent at all.
        func makeRoom(for item: some Encodable) throws -> Bool {
            let added = try encode(item).count + 1   // and a comma
            guard emptySize + added <= maxRequestBytes else {
                leftOut = true
                return false
            }
            if size + added > maxRequestBytes {
                requests.append(try encode(body))
                body = ItemsBody()
                size = emptySize
            }
            size += added
            return true
        }

        for item in documents {
            let document = ItemsBody.Document(name: item.id, fingerprint: item.fingerprint, json: item.json)
            if try makeRoom(for: document) { body.documents.append(document) }
        }
        for item in workouts {
            let workout = ItemsBody.Workout(
                id: item.id, startedAt: item.startedAt, fingerprint: item.fingerprint, json: item.json)
            if try makeRoom(for: workout) { body.workouts.append(workout) }
        }
        if size > emptySize { requests.append(try encode(body)) }
        return (requests, leftOut)
    }

    // MARK: Values

    private static func encode(_ value: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        return try encoder.encode(value)
    }

    /// ISO 8601, with or without milliseconds.
    private static func date(_ text: String) throws -> Date {
        if let date = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
            return date
        }
        return try Date(text, strategy: .iso8601)
    }
}

/// The inbox answered, but not with what the wire format says.
private struct WrongAnswer: Error {}

private struct SyncBody: Encodable {
    let workouts: [ShareChecklist.Entry]
    let documents: [String: String]
}

private struct ItemsBody: Encodable {
    struct Workout: Encodable {
        let id: String
        let startedAt: Int
        let fingerprint: String
        let json: String
    }

    struct Document: Encodable {
        let name: String
        let fingerprint: String
        let json: String
    }

    var workouts: [Workout] = []
    var documents: [Document] = []
}

private struct SyncReply: Decodable {
    struct Plan: Decodable {
        let receipt: String
        let receivedAt: String
        let json: String
    }

    let needWorkouts: [String]
    let needDocuments: [String]
    let plans: [Plan]
}

private struct StoredReply: Decodable {
    let stored: Int
}

private struct ResultReply: Decodable {
    let ok: Bool
}
