import Foundation

/// Whatever puts the card on the Lock Screen (a Live Activity in the app, a fake in tests).
@MainActor
public protocol WorkoutCardShowing: AnyObject {
    /// Whether Live Activities are on in Settings.
    var isAllowed: Bool { get }
    /// The system only lets an app on screen start a card. Updating and removing one works from the background too.
    var isAppInForeground: Bool { get }
    /// The card on screen now. Nil if there is none, it was swiped away, or the system ended it.
    var shown: ShownWorkoutCard? { get }

    /// Removes every other card first, so there are never two.
    func start(_ card: WorkoutCard, workoutID: UUID) throws
    func update(to card: WorkoutCard)
    /// Removes every card at once, including leftovers.
    func endAll()
    /// Returns when the system has been given every change made so far.
    func waitForChanges() async
}

/// A card on screen and the workout it belongs to.
public struct ShownWorkoutCard: Equatable, Sendable {
    public let workoutID: UUID
    public let card: WorkoutCard

    public init(workoutID: UUID, card: WorkoutCard) {
        self.workoutID = workoutID
        self.card = card
    }
}
