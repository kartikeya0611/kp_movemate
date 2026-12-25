import ActivityKit
import Foundation
import WorkoutCore

/// Describes the Lock Screen card to the system. The app starts it with these; the widget extension draws it.
struct WorkoutCardAttributes: ActivityAttributes {
    typealias ContentState = WorkoutCard

    /// The workout the card belongs to. It never changes: another workout gets a new card.
    let workoutID: UUID
}
