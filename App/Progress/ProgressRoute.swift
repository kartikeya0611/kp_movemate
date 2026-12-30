import Foundation

/// The screens that open from the Progress tab.
enum ProgressRoute: Hashable {
    case exercises
    /// The exercise's id.
    case exercise(UUID)
    case bodyWeight
    case muscles
}
