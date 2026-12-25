#if DEBUG
import Foundation
import WorkoutCore

/// An inbox inside the app for UI tests (`-uiTestMusePlan`): it says it has everything the phone has, and holds
/// one plan from Muse until it is told what happened to it.
actor FakeInbox: InboxTransport {
    private static let plan = """
        {"version": 1, "exercises": [], "planDays": [{"name": "Pull", "sortOrder": 1, "exercises": [
          {"exercise": "Lat Pulldown", "targetSets": 4, "repRangeLow": 8, "repRangeHigh": 12, "restSeconds": 150}
        ]}]}
        """

    private struct Answer: Encodable {
        struct Plan: Encodable {
            let receipt = "ui-test-plan"
            let receivedAt = "2026-12-26T09:30:00.000Z"
            let json = FakeInbox.plan
        }

        let needWorkouts: [String] = []
        let needDocuments: [String] = []
        let plans: [Plan]
    }

    private var planIsWaiting = true

    func post(_ path: String, body: Data) async throws(InboxError) -> Data {
        switch path {
        case "/app/sync":
            do {
                return try JSONEncoder().encode(Answer(plans: planIsWaiting ? [.init()] : []))
            } catch {
                throw .unavailable
            }
        case "/app/plans/result":
            planIsWaiting = false
            return Data(#"{"ok":true}"#.utf8)
        default:
            throw .notFound
        }
    }
}
#endif
