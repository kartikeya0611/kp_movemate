import Foundation
@testable import WorkoutCore

/// The `/app/*` part of `inbox/worker.js`, in memory, including what it refuses.
actor FakeInbox: InboxTransport {
    struct Request: Sendable {
        let path: String
        let body: Data
    }

    struct Workout: Equatable, Sendable {
        let startedAt: Int
        let fingerprint: String
        let json: String
    }

    struct Document: Equatable, Sendable {
        let fingerprint: String
        let json: String
    }

    struct Plan: Sendable {
        let receipt: String
        let receivedAt: String
        let json: String
        var status = "waiting"
        var detail = ""
    }

    private(set) var requests: [Request] = []
    private(set) var workouts: [String: Workout] = [:]
    private(set) var documents: [String: Document] = [:]
    private(set) var plans: [Plan] = []

    /// Requests, counted from 0, that fail instead of being handled.
    private var failures: [Int: InboxError] = [:]
    /// Requests that are handled, but whose answer never arrives.
    private var lost: Set<Int> = []
    /// Given instead of the real answer for a path, without handling the request.
    private var answers: [String: String] = [:]
    private var held: Set<Int> = []
    private var paused: [Int: CheckedContinuation<Void, Never>] = [:]
    private var waiting: [Int: CheckedContinuation<Void, Never>] = [:]

    var paths: [String] { requests.map(\.path) }

    func add(_ plan: Plan) { plans.append(plan) }
    func fail(request: Int, with error: InboxError) { failures[request] = error }
    func stopFailing(request: Int) { failures[request] = nil }
    func answer(_ path: String, with reply: String?) { answers[path] = reply }
    func loseAnswer(to request: Int) { lost.insert(request) }

    /// As after the database was deleted.
    func empty() {
        workouts = [:]
        documents = [:]
        plans = []
    }

    // MARK: Pausing

    /// Makes the request with this number wait until `release`.
    func hold(request: Int) { held.insert(request) }

    /// Returns once the held request has arrived.
    func arrival(of request: Int) async {
        guard paused[request] == nil else { return }
        await withCheckedContinuation { waiting[request] = $0 }
    }

    func release(request: Int) {
        held.remove(request)
        paused.removeValue(forKey: request)?.resume()
    }

    // MARK: Answering

    func post(_ path: String, body: Data) async throws(InboxError) -> Data {
        let number = requests.count
        requests.append(Request(path: path, body: body))
        if held.contains(number) {
            await withCheckedContinuation { continuation in
                paused[number] = continuation
                waiting.removeValue(forKey: number)?.resume()
            }
        }
        if let error = failures[number] { throw error }
        if let reply = answers[path] { return Data(reply.utf8) }
        // Too large is a 413, and everything else that is refused a 400.
        guard body.count <= 1_000_000,
              let sent = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        else { throw .unavailable }
        let reply: [String: Any]
        switch path {
        case "/app/sync": reply = try sync(sent)
        case "/app/items": reply = try store(sent)
        case "/app/plans/result": reply = try result(sent)
        default: throw .notFound
        }
        guard !lost.contains(number), let data = try? JSONSerialization.data(withJSONObject: reply)
        else { throw .unavailable }
        return data
    }

    private func text(_ value: Any?) -> String? {
        (value as? String).flatMap { $0.isEmpty ? nil : $0 }
    }

    private func sync(_ sent: [String: Any]) throws(InboxError) -> [String: Any] {
        guard let listed = sent["workouts"] as? [[String: Any]],
              let prints = sent["documents"] as? [String: String],
              listed.allSatisfy({ text($0["id"]) != nil && text($0["fingerprint"]) != nil }),
              prints.allSatisfy({ ["plan", "body"].contains($0.key) && !$0.value.isEmpty })
        else { throw .unavailable }
        let ids = listed.compactMap { text($0["id"]) }
        workouts = workouts.filter { ids.contains($0.key) }
        let waitingPlans = plans.filter { $0.status == "waiting" }
            .sorted { $0.receivedAt < $1.receivedAt }
        return [
            "needWorkouts": listed.compactMap { item -> String? in
                guard let id = text(item["id"]), workouts[id]?.fingerprint != text(item["fingerprint"]) else { return nil }
                return id
            },
            "needDocuments": prints.filter { documents[$0.key]?.fingerprint != $0.value }.map(\.key),
            "plans": waitingPlans.map { ["receipt": $0.receipt, "receivedAt": $0.receivedAt, "json": $0.json] },
        ]
    }

    private func store(_ sent: [String: Any]) throws(InboxError) -> [String: Any] {
        guard let newWorkouts = sent["workouts"] as? [[String: Any]],
              let newDocuments = sent["documents"] as? [[String: Any]],
              newWorkouts.count <= 25,
              newWorkouts.allSatisfy({
                  text($0["id"]) != nil && text($0["fingerprint"]) != nil && text($0["json"]) != nil
                      && $0["startedAt"] is Int
              }),
              newDocuments.allSatisfy({
                  ["plan", "body"].contains(text($0["name"])) && text($0["fingerprint"]) != nil && text($0["json"]) != nil
              }),
              Set(newDocuments.compactMap { text($0["name"]) }).count == newDocuments.count
        else { throw .unavailable }
        for item in newWorkouts {
            guard let id = text(item["id"]), let startedAt = item["startedAt"] as? Int,
                  let fingerprint = text(item["fingerprint"]), let json = text(item["json"])
            else { throw .unavailable }
            workouts[id] = Workout(startedAt: startedAt, fingerprint: fingerprint, json: json)
        }
        for item in newDocuments {
            guard let name = text(item["name"]), let fingerprint = text(item["fingerprint"]),
                  let json = text(item["json"])
            else { throw .unavailable }
            documents[name] = Document(fingerprint: fingerprint, json: json)
        }
        return ["stored": newWorkouts.count + newDocuments.count]
    }

    private func result(_ sent: [String: Any]) throws(InboxError) -> [String: Any] {
        guard let receipt = text(sent["receipt"]), let status = sent["status"] as? String,
              ["applied", "unchanged", "rejected", "undone"].contains(status), let detail = sent["detail"] as? String
        else { throw .unavailable }
        guard let index = plans.firstIndex(where: { $0.receipt == receipt }) else { throw .notFound }
        plans[index].status = status
        plans[index].detail = detail
        return ["ok": true]
    }
}
