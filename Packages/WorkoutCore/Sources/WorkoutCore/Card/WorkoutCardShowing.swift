import Foundation

/// Whatever puts the card on the Lock Screen (a Live Activity in the app, a fake in tests).
@MainActor
public protocol WorkoutCardShowing: AnyObject {
    /// Whether Live Activities are on in Settings.
    var isAllowed: Bool { get }
    /// The system only lets an app on screen start a card, or one running the card's own button.
    /// Updating and removing a card works from the background too.
    var isAppInForeground: Bool { get }
    /// The card on screen now. Nil if there is none, it was swiped away, or the system ended it.
    /// A pair is shown for as long as its second card is there or still to come.
    var shown: ShownWorkoutCard? { get }

    /// Removes every other card first, so there are never two.
    func start(_ card: WorkoutCard, workoutID: UUID) throws
    /// Shows the counting card, and has the system swap it for the other one, with an alert, at the end.
    /// Removes every other card once both are set. On a throw, the cards on screen are as they were.
    func startPair(_ pair: CardPair, workoutID: UUID) throws
    /// Changes the normal card, which a pair becomes at its end. A pair before its end can't be changed.
    func update(to card: WorkoutCard)
    /// Removes every card at once, including leftovers.
    func endAll()
    /// Returns when the system has been given every change made so far.
    func waitForChanges() async
}

/// The two cards of a countdown: one that counts, and one that takes its place at the end with its own alert.
/// The system can't change them once they are set, so any difference means a new pair.
public struct CardPair: Equatable, Sendable {
    public let counting: WorkoutCard
    public let after: WorkoutCard
    public let endsAt: Date
    public let alertTitle: String
    public let alertBody: String

    public init(counting: WorkoutCard, after: WorkoutCard, endsAt: Date, alertTitle: String, alertBody: String) {
        self.counting = counting
        self.after = after
        self.endsAt = endsAt
        self.alertTitle = alertTitle
        self.alertBody = alertBody
    }
}

/// What is on screen and the workout it belongs to.
public struct ShownWorkoutCard: Equatable, Sendable {
    public let workoutID: UUID
    /// The counting card of a pair, before its end.
    public let card: WorkoutCard
    /// Nil for one normal card.
    public let pair: CardPair?
    /// False after the counting card of a pair was swiped away. The other card and its alert still come.
    public let isCountingVisible: Bool

    public init(workoutID: UUID, card: WorkoutCard, pair: CardPair? = nil, isCountingVisible: Bool = true) {
        self.workoutID = workoutID
        self.card = card
        self.pair = pair
        self.isCountingVisible = isCountingVisible
    }
}
