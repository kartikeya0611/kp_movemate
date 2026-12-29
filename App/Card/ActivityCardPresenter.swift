import ActivityKit
import UIKit
import WorkoutCore

/// Puts the card on the Lock Screen as a Live Activity. `WorkoutCardController` decides what it shows and when.
///
/// The system's calls to update and end a card take time, but the controller needs an answer at once.
/// So this class remembers what it last asked for, and sends the changes one after another in the background.
@MainActor
final class ActivityCardPresenter: WorkoutCardShowing {
    private typealias CardActivity = Activity<WorkoutCardAttributes>

    /// Called when the user swiped the card away. Never called for a card the app ended itself.
    var onDismissed: (() -> Void)?

    /// The card this class started or took over, or nil. The user or the system may have ended it since: see `shown`.
    private var current: CardActivity?
    /// The card last sent to `current`. The activity's own `content` only changes once the system has handled it.
    private var sentCard: WorkoutCard?
    /// Waits for `current` to be swiped away.
    private var dismissalWatch: Task<Void, Never>?
    /// The newest change on its way to the system. Each one waits for the one before it.
    private var lastChange: Task<Void, Never>?
    /// The second look for cards from the last run. Cancelled by `endAll`, which leaves nothing to look for.
    private var launchCheck: Task<Void, Never>?

    /// Takes over a card that is still running from the last time the app ran.
    init() {
        takeOverRunningCard()
        // In a task, because this runs in `WorkoutApp.init`, before `UIApplication.shared` exists.
        launchCheck = Task { [weak self] in
            // Without this, a card that `endAll` is still removing could be taken over again.
            guard !Task.isCancelled, let self else { return }
            // In case the system's list wasn't ready in `init`.
            if current == nil { takeOverRunningCard() }
            endSurplusCards()
        }
    }

    private struct NotBuiltYet: Error {}

    // MARK: - WorkoutCardShowing

    var isAllowed: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    var isAppInForeground: Bool {
        UIApplication.shared.applicationState != .background
    }

    var shown: ShownWorkoutCard? {
        guard let current, let sentCard, Self.isRunning(current) else { return nil }
        return ShownWorkoutCard(workoutID: current.attributes.workoutID, card: sentCard)
    }

    func start(_ card: WorkoutCard, workoutID: UUID) throws {
        endAll()
        // If this throws, `shown` is nil, which is right: the old cards are on their way out.
        let activity = try CardActivity.request(
            attributes: WorkoutCardAttributes(workoutID: workoutID), content: Self.content(for: card)
        )
        follow(activity, card: card)
    }

    /// Not built yet, so the notification announces every end.
    func startPair(_ pair: CardPair, workoutID: UUID) throws {
        throw NotBuiltYet()
    }

    func update(to card: WorkoutCard) {
        guard let current else { return }
        sentCard = card
        // The compiler can't tell this is safe: `Activity` isn't marked `Sendable`, although its `update` and `end`
        // are made to be called from anywhere and run off the main actor.
        nonisolated(unsafe) let activity = current
        send { await activity.update(Self.content(for: card)) }
    }

    func endAll() {
        launchCheck?.cancel()
        let old = current
        dismissalWatch?.cancel()
        dismissalWatch = nil
        current = nil
        sentCard = nil

        var activities = CardActivity.activities
        // In case the system's list doesn't have a card that was only just started.
        if let old, !activities.contains(where: { $0.id == old.id }) { activities.append(old) }
        end(activities)
    }

    func waitForChanges() async {
        await lastChange?.value
    }

    // MARK: - Private

    /// Whether the card can still change. One the system ended after 8 hours can't, though it may still be on screen.
    private static func isRunning(_ activity: CardActivity) -> Bool {
        switch activity.activityState {
        case .active, .stale: true
        case .pending, .ended, .dismissed: false
        @unknown default: false
        }
    }

    private static func content(for card: WorkoutCard) -> ActivityContent<WorkoutCard> {
        // From the end of the rest the card is out of date: if the system redraws it, Skip goes.
        ActivityContent(state: card, staleDate: card.rest?.endsAt)
    }

    private func follow(_ activity: CardActivity, card: WorkoutCard) {
        current = activity
        sentCard = card
        dismissalWatch = Task { [weak self] in
            for await state in activity.activityStateUpdates where state == .dismissed {
                self?.wasDismissed(activity.id)
                return
            }
        }
    }

    private func wasDismissed(_ id: String) {
        // A card the app ended is no longer `current`, so its dismissal isn't mistaken for a swipe.
        guard current?.id == id else { return }
        current = nil
        sentCard = nil
        dismissalWatch = nil
        onDismissed?()
    }

    private func takeOverRunningCard() {
        guard let running = CardActivity.activities.first(where: Self.isRunning) else { return }
        follow(running, card: running.content.state)
    }

    /// There should be at most one running card, but a crash can leave more. One the system ended after 8 hours stays:
    /// its workout may be unfinished, and in the background nothing could replace it. `endAll` removes it.
    private func endSurplusCards() {
        end(CardActivity.activities.filter { $0.id != current?.id && Self.isRunning($0) })
    }

    private func end(_ activities: [CardActivity]) {
        guard !activities.isEmpty else { return }
        send {
            for activity in activities {
                nonisolated(unsafe) let activity = activity // see `update`
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    /// Runs `change` after the ones before it. The app may be in the background, woken by the Watch,
    /// so it asks for time to finish.
    private func send(_ change: @escaping @MainActor () async -> Void) {
        let previous = lastChange
        let backgroundTime = BackgroundTime(name: "Lock Screen card")
        lastChange = Task {
            await previous?.value
            await change()
            backgroundTime.end()
        }
    }
}

/// Keeps the app running in the background until `end` is called or the system's time limit is reached.
@MainActor
private final class BackgroundTime {
    private var id = UIBackgroundTaskIdentifier.invalid

    init(name: String) {
        // The system closes an app that doesn't end its task when the time is up.
        id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in self?.end() }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
