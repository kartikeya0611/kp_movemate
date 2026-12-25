import Foundation
import WorkoutCore

/// What the body weight form opens on: a new entry, or one to correct.
enum BodyWeightFormTarget: Identifiable {
    /// Starts at the latest weight; nil the first time.
    case add(latestWeightKg: Double?)
    case edit(BodyWeightEntry)

    /// The entry's id; nil for a new one.
    var id: UUID? {
        switch self {
        case .add: nil
        case .edit(let entry): entry.id
        }
    }
}
