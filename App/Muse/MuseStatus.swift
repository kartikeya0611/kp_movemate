import Foundation
import WorkoutCore

/// What the Muse screens show, as plain values, so that previews don't need a connector.
struct MuseStatus {
    var state = MuseConnectionState.notSetUp
    var isConnecting = false
    var inboxURL: URL?
    var lastSentAt: Date?
    var sendingProblem: SendingProblem?
    var update: MusePlanUpdate?
    var removalQuestion: RemovalQuestion?
    var planProblem: PlanProblem?
    /// Undo and answers have to wait: the workout's screen may be about a day they would change.
    var isWorkoutUnfinished = false
}

extension MuseConnector {
    var status: MuseStatus {
        MuseStatus(
            state: state, isConnecting: isConnecting, inboxURL: inboxURL, lastSentAt: lastSentAt,
            sendingProblem: sendingProblem, update: update, removalQuestion: removalQuestion, planProblem: problem,
            isWorkoutUnfinished: isWorkoutUnfinished)
    }
}
