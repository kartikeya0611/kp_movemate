import ActivityKit
import Foundation
import WorkoutCore

/// Describes the Lock Screen card to the system. The app starts it with these; the widget extension draws it.
struct WorkoutCardAttributes: ActivityAttributes {
    typealias ContentState = WorkoutCard

    /// The workout the card belongs to. It never changes: another workout gets a new card.
    let workoutID: UUID
    /// Set on the two cards of a countdown, nil on a normal card. Optional, so that a card made by an older
    /// version of the app can still be read.
    var pair: PairPart?

    /// What a relaunched app needs to recognise a `CardPair`. The cards themselves are the activities' content.
    struct PairPart: Codable, Hashable {
        /// True for the card that counts, false for the one that takes its place at the end.
        let isCounting: Bool
        let endsAt: Date
        let alertTitle: String
        let alertBody: String
    }
}
