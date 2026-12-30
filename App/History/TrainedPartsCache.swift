import SwiftData
import WorkoutCore

/// What each workout trained, worked out when a card first asks and then kept, so that a card scrolling back costs
/// nothing. `HistoryList` takes a new, empty one when something may have changed.
@MainActor
final class TrainedPartsCache {
    private var known: [PersistentIdentifier: Set<BodyPart>] = [:]

    /// Only for a workout that is alive.
    func parts(of workout: Workout) -> Set<BodyPart> {
        if let parts = known[workout.persistentModelID] { return parts }
        let parts = TrainedParts.parts(in: [workout], targets: BodyLibrary.targets)
        known[workout.persistentModelID] = parts
        return parts
    }
}
