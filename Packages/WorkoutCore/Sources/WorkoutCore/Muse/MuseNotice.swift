import Foundation

/// The one line about Muse on the Plan tab.
public enum MuseNotice: Equatable, Sendable {
    /// A plan is here, and an unfinished workout holds it back.
    case heldBack
    case removal(days: [String])
    /// Muse's plan couldn't be used.
    case unusable
    /// No days when only the exercise library changed.
    case updated(days: [String])

    /// The most important thing to say, or nil. A held back plan and an open question stay until they are
    /// settled; the others go once the user has seen them.
    public init?(
        isWaitingForWorkout: Bool, removalQuestion: RemovalQuestion?, problem: PlanProblem?,
        update: MusePlanUpdate?, isSeen: Bool
    ) {
        if isWaitingForWorkout {
            self = .heldBack
        } else if let removalQuestion {
            self = .removal(days: removalQuestion.days)
        } else if isSeen {
            return nil
        } else if problem != nil {
            self = .unusable
        } else if let update {
            self = .updated(days: update.days)
        } else {
            return nil
        }
    }

    public var text: String {
        switch self {
        case .heldBack: "Muse's new plan is ready after this workout"
        case .removal(let days): "Muse suggests removing \(MuseText.list(days))"
        case .unusable: "Muse's plan couldn't be used"
        case .updated(let days):
            switch days.count {
            case 0: "Muse updated your exercises"
            case 1: "Muse updated \(days[0])"
            default: "Muse updated \(days.count) days"
            }
        }
    }

    /// What tapping the line does, or nil when there is nothing to tap.
    public var action: String? {
        switch self {
        case .heldBack: nil
        case .removal: "Review"
        case .unusable: "See why"
        case .updated: "See changes"
        }
    }
}

extension MusePlanUpdate {
    /// The days that were added, changed or removed.
    public var days: [String] { (addedDays + changedDays).map(\.name) }
}
