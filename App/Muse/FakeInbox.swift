#if DEBUG
import Foundation
import WorkoutCore

/// An inbox inside the app for UI tests: it says it has everything the phone has, and holds one plan from Muse
/// until it is told what happened to it.
actor FakeInbox: InboxTransport {
    /// `-uiTestMusePlan`: Lat Pulldown gets 4 sets.
    static let change = """
        {"version": 1, "exercises": [], "planDays": [{"name": "Pull", "sortOrder": 1, "exercises": [
          {"exercise": "Lat Pulldown", "targetSets": 4, "repRangeLow": 8, "repRangeHigh": 12, "restSeconds": 150}
        ]}]}
        """

    /// `-uiTestMuseRemoval`: suggests removing Push, and nothing else.
    static let removal = """
        {"version": 1, "exercises": [], "planDays": [], "removeDays": ["Push"]}
        """

    /// `-uiTestMusePlanAfterWorkout`: Push is only Lat Pulldown.
    static let afterWorkout = """
        {"version": 1, "exercises": [], "planDays": [{"name": "Push", "sortOrder": 2, "exercises": [
          {"exercise": "Lat Pulldown", "targetSets": 4, "repRangeLow": 8, "repRangeHigh": 12, "restSeconds": 150}
        ]}]}
        """

    private struct Sync: Decodable {
        struct Workout: Decodable {}
        let workouts: [Workout]
    }

    private struct Answer: Encodable {
        struct Plan: Encodable {
            let receipt = "ui-test-plan"
            let receivedAt = "2026-12-26T09:30:00.000Z"
            let json: String
        }

        let needWorkouts: [String] = []
        let needDocuments: [String] = []
        let plans: [Plan]
    }

    private let plan: String
    private var planIsWaiting = true
    /// Whether the plan comes only once the phone has a finished workout.
    private let waitsForWorkout: Bool

    init(plan: String, waitsForWorkout: Bool = false) {
        self.plan = plan
        self.waitsForWorkout = waitsForWorkout
    }

    func post(_ path: String, body: Data) async throws(InboxError) -> Data {
        switch path {
        case "/app/sync":
            do {
                let comes = try !waitsForWorkout || !JSONDecoder().decode(Sync.self, from: body).workouts.isEmpty
                return try JSONEncoder().encode(Answer(plans: planIsWaiting && comes ? [.init(json: plan)] : []))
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
