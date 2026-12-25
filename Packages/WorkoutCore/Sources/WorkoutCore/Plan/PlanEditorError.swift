import Foundation

/// Why a plan edit was refused. The description is a sentence that can be shown to the user.
public enum PlanEditorError: Error, Equatable, LocalizedError {
    case emptyName
    /// Carries the name as the existing day spells it.
    case nameTaken(String)

    public var errorDescription: String? {
        switch self {
        case .emptyName:
            "Give the day a name."
        case let .nameTaken(name):
            "You already have a day called \(name)."
        }
    }
}
