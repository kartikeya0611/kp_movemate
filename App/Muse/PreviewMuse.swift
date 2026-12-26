#if DEBUG
import Foundation
import SwiftData
import WorkoutCore

/// Made-up states of the connector, for previews only.
@MainActor
enum PreviewMuse {
    private static let yesterday = Date.now.addingTimeInterval(-86_400)

    static let connected = MuseStatus(
        state: .on, inboxURL: URL(string: "https://inbox.example"), lastSentAt: .now)

    static let updated = with {
        $0.update = update
    }
    static let updatedWithRemoval = with {
        $0.update = update
        $0.removalQuestion = question
    }
    static let removal = with {
        $0.removalQuestion = question
    }
    static let duringWorkout = with {
        $0.update = update
        $0.removalQuestion = question
        $0.isWorkoutUnfinished = true
    }
    static let keyRefused = with {
        $0.lastSentAt = yesterday
        $0.sendingProblem = .keyRefused
        $0.planProblem = PlanProblem(
            receivedAt: yesterday, reason: "Sets must be from 1 to 20. (planDays[0].exercises[2].targetSets)",
            planWasChanged: false)
    }
    static let notSent = with {
        $0.lastSentAt = .now.addingTimeInterval(-3 * 86_400)
        $0.sendingProblem = .notSent(since: .now.addingTimeInterval(-3 * 86_400))
    }
    static let off = with {
        $0.state = .off
        $0.lastSentAt = yesterday
    }

    private static func with(_ change: (inout MuseStatus) -> Void) -> MuseStatus {
        var status = connected
        change(&status)
        return status
    }

    private static let question = RemovalQuestion(
        days: ["Upper"], receipt: "preview", isWholePlan: false, receivedAt: yesterday)

    private static let update: MusePlanUpdate = {
        // Not shown anywhere, but an update can't be made without it.
        let plan: PlanPicture
        do {
            plan = try PlanPicture.take(in: PreviewPlan.container.mainContext)
        } catch {
            fatalError("Preview plan failed: \(error)")
        }
        return MusePlanUpdate(
            receivedAt: yesterday, receipts: ["preview"],
            addedDays: [.init(name: "Arms", lines: ["+ Cable Curl 3×10–12"])],
            changedDays: [.init(name: "Pull", lines: [
                "+ Cable Rope Face Pull 3×12–15", "− Pec Deck", "Lat Pulldown: 3→4 sets",
                "Incline Dumbbell Curl: rest 90→60 s",
            ])],
            unchangedDays: ["Push", "Legs", "Upper", "Delts + Arms"], libraryLines: ["New: Cable Rope Face Pull"],
            before: plan, after: plan)
    }()
}
#endif
