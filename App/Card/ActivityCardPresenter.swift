import ActivityKit
import UIKit
import WorkoutCore

/// Puts the card on the Lock Screen as a Live Activity. `WorkoutCardController` decides what it shows and when.
///
/// The system's calls to update and end a card take time, but the controller needs an answer at once.
/// So this class remembers what it last asked for, and sends the changes one after another in the background.
///
/// A pair is two activities: the counting one, already ended with the countdown's end as its removal date, and one
/// scheduled to begin at that moment with an alert. The system does the swap, so the app needn't be running.
@MainActor
final class ActivityCardPresenter: WorkoutCardShowing {
    private typealias CardActivity = Activity<WorkoutCardAttributes>

    /// The two activities of a `CardPair` whose end is still to come.
    private struct RunningPair {
        let plan: CardPair
        /// Nil if it was already gone when the app was launched.
        let counting: CardActivity?
        let scheduled: CardActivity
        var isCountingVisible: Bool
    }

    /// Called when the user swiped a card away, or when a pair's scheduled card is gone before its end.
    /// Never called for a card the app ended itself.
    var onDismissed: (() -> Void)?

    /// The normal card this class started or took over, or nil. The user or the system may have ended it since:
    /// see `shown`. A pair's scheduled card becomes this at its end.
    private var current: CardActivity?
    /// The card last sent to `current`. The activity's own `content` only changes once the system has handled it.
    private var sentCard: WorkoutCard?
    /// The pair this class started or took over, until its end. Never set together with `current`.
    private var pair: RunningPair?
    /// Follow the states of `current`, or of both cards of `pair`.
    private var stateWatches: [Task<Void, Never>] = []
    /// Set while `sentCard` waits for `current` to begin: its end has come, but the system hasn't shown it yet.
    private var heldUpdate: BackgroundTime?
    /// The newest change on its way to the system. Each one waits for the one before it.
    private var lastChange: Task<Void, Never>?
    /// The second look for cards from the last run. Cancelled by `endAll`, which leaves nothing to look for.
    private var launchCheck: Task<Void, Never>?

    /// Takes over a card that is still running from the last time the app ran.
    init() {
        takeOverCards()
        // In a task, because this runs in `WorkoutApp.init`, before `UIApplication.shared` exists.
        launchCheck = Task { [weak self] in
            // Without this, a card that `endAll` is still removing could be taken over again.
            guard !Task.isCancelled, let self else { return }
            // In case the system's list wasn't ready in `init`.
            if current == nil, pair == nil { takeOverCards() }
            endSurplusCards()
        }
    }

    // MARK: - WorkoutCardShowing

    var isAllowed: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    var isAppInForeground: Bool {
        UIApplication.shared.applicationState != .background
    }

    /// Reading this can change state: a pair whose end has come becomes the normal card first.
    var shown: ShownWorkoutCard? {
        makePairNormalIfOver()
        if let pair {
            guard Self.isRunningOrPending(pair.scheduled) else { return nil }
            return ShownWorkoutCard(
                workoutID: pair.scheduled.attributes.workoutID, card: pair.plan.counting, pair: pair.plan,
                isCountingVisible: pair.isCountingVisible
            )
        }
        // One that is still pending counts too. If it didn't, a new card would replace it before its alert.
        guard let current, let sentCard, Self.isRunningOrPending(current) else { return nil }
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

    func startPair(_ plan: CardPair, workoutID: UUID) throws {
        let old = allActivities()
        func attributes(isCounting: Bool) -> WorkoutCardAttributes {
            WorkoutCardAttributes(workoutID: workoutID, pair: .init(
                isCounting: isCounting, endsAt: plan.endsAt, alertTitle: plan.alertTitle, alertBody: plan.alertBody
            ))
        }
        // The card with the alert comes first: without it, the other one is worth nothing.
        let scheduled = try CardActivity.request(
            attributes: attributes(isCounting: false), content: Self.content(for: plan.after), pushType: nil,
            style: .standard,
            alertConfiguration: AlertConfiguration(
                title: "\(plan.alertTitle)", body: "\(plan.alertBody)", sound: .default
            ),
            start: plan.endsAt
        )
        let countingContent = ActivityContent(state: plan.counting, staleDate: plan.endsAt)
        let counting: CardActivity
        do {
            counting = try CardActivity.request(attributes: attributes(isCounting: true), content: countingContent)
        } catch {
            end([scheduled])
            throw error
        }

        forgetCards()
        follow(RunningPair(plan: plan, counting: counting, scheduled: scheduled, isCountingVisible: true))
        // Ended at once, so that the system removes it at the right moment even if the app isn't running then.
        nonisolated(unsafe) let activity = counting // see `sendUpdate`
        send { await activity.end(countingContent, dismissalPolicy: .after(plan.endsAt)) }
        end(old)
    }

    func update(to card: WorkoutCard) {
        makePairNormalIfOver()
        guard let current else { return }
        sentCard = card
        // `stateChanged` sends it as soon as the card has begun.
        guard current.activityState != .pending else {
            if heldUpdate == nil { heldUpdate = BackgroundTime(name: "Card about to begin") }
            return
        }
        sendUpdate(card, to: current)
    }

    func endAll() {
        launchCheck?.cancel()
        let activities = allActivities()
        forgetCards()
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

    /// Like `isRunning`, or scheduled and still to come.
    private static func isRunningOrPending(_ activity: CardActivity) -> Bool {
        activity.activityState == .pending || isRunning(activity)
    }

    private static func content(for card: WorkoutCard) -> ActivityContent<WorkoutCard> {
        // From the end of the rest the card is out of date: if the system redraws it, Skip goes.
        ActivityContent(state: card, staleDate: card.rest?.endsAt)
    }

    private func sendUpdate(_ card: WorkoutCard, to activity: CardActivity) {
        // The compiler can't tell this is safe: `Activity` isn't marked `Sendable`, although its `update` and `end`
        // are made to be called from anywhere and run off the main actor.
        nonisolated(unsafe) let activity = activity
        send { await activity.update(Self.content(for: card)) }
        dropHeldUpdate()
    }

    /// Every card the system knows, in any state, and ours in case one was only just started and isn't listed yet.
    private func allActivities() -> [CardActivity] {
        var activities = CardActivity.activities
        for own in [current, pair?.counting, pair?.scheduled].compactMap(\.self)
        where !activities.contains(where: { $0.id == own.id }) {
            activities.append(own)
        }
        return activities
    }

    private func follow(_ activity: CardActivity, card: WorkoutCard) {
        current = activity
        sentCard = card
        watchState(of: activity)
    }

    private func follow(_ newPair: RunningPair) {
        pair = newPair
        watchState(of: newPair.scheduled)
        if let counting = newPair.counting { watchState(of: counting) }
    }

    /// Stops following every card, without ending any.
    private func forgetCards() {
        for watch in stateWatches { watch.cancel() }
        stateWatches = []
        current = nil
        sentCard = nil
        pair = nil
        dropHeldUpdate()
    }

    private func dropHeldUpdate() {
        heldUpdate?.end()
        heldUpdate = nil
    }

    private func watchState(of activity: CardActivity) {
        stateWatches.append(Task { [weak self] in
            for await state in activity.activityStateUpdates {
                // Cancelled by `forgetCards`: the app ended this card itself.
                guard !Task.isCancelled else { return }
                self?.stateChanged(of: activity.id, to: state)
                if state == .dismissed { return }
            }
        })
    }

    private func stateChanged(of id: String, to state: ActivityState) {
        makePairNormalIfOver()
        if let pair, id == pair.counting?.id {
            // The system removes this card at the end. Only an earlier removal is a swipe.
            guard state == .dismissed, pair.plan.endsAt.timeIntervalSinceNow > 1 else { return }
            self.pair?.isCountingVisible = false
            onDismissed?()
        } else if let pair, id == pair.scheduled.id {
            // Gone before its end, so its alert won't come.
            guard state == .dismissed || state == .ended else { return }
            forgetCards()
            onDismissed?()
        } else if id == current?.id {
            if state == .dismissed {
                forgetCards()
                onDismissed?()
            } else if state != .pending, heldUpdate != nil, let current, let sentCard {
                sendUpdate(sentCard, to: current)
            }
        }
    }

    /// From its end on, or once the system has begun it, a pair's scheduled card is the normal card.
    /// If the system began it before `endsAt`, its alert came early while the countdown still runs. The controller then
    /// sees no pair and sets another alert for the end, so there could be two. That is accepted: never none.
    private func makePairNormalIfOver() {
        guard let pair, pair.plan.endsAt <= .now || Self.isRunning(pair.scheduled) else { return }
        // Its state is already being followed.
        current = pair.scheduled
        sentCard = pair.plan.after
        self.pair = nil
    }

    private func takeOverCards() {
        let activities = CardActivity.activities
        if let found = Self.findPair(in: activities) {
            follow(found)
            return
        }
        let running = activities.filter(Self.isRunning)
        // If a crash left both cards of a pair running, the counting one is the leftover.
        guard let card = running.first(where: { $0.attributes.pair?.isCounting != true }) ?? running.first else { return }
        follow(card, card: card.content.state)
    }

    /// The pair the last run left, if its scheduled card is still to come. One that has begun is a normal card.
    private static func findPair(in activities: [CardActivity]) -> RunningPair? {
        let pairs = activities.compactMap { scheduled -> RunningPair? in
            guard scheduled.activityState == .pending, let part = scheduled.attributes.pair, !part.isCounting else {
                return nil
            }
            let counting = activities.first {
                $0.activityState == .ended && $0.attributes.workoutID == scheduled.attributes.workoutID
                    && $0.attributes.pair?.isCounting == true && $0.attributes.pair?.endsAt == part.endsAt
            }
            let after = scheduled.content.state
            // Without its counting card (swiped away, or never set) it still has to be known, so that
            // `WorkoutCardController` schedules the notification before it goes. `after` stands in for the missing
            // card: it never equals one that counts, so this pair is always replaced.
            let plan = CardPair(
                counting: counting?.content.state ?? after, after: after, endsAt: part.endsAt,
                alertTitle: part.alertTitle, alertBody: part.alertBody
            )
            return RunningPair(
                plan: plan, counting: counting, scheduled: scheduled, isCountingVisible: counting != nil
            )
        }
        return pairs.first(where: \.isCountingVisible) ?? pairs.first
    }

    /// There should be at most one card or pair, but a crash can leave more. One the system ended after 8 hours stays:
    /// its workout may be unfinished, and in the background nothing could replace it. `endAll` removes it.
    private func endSurplusCards() {
        let own = [current?.id, pair?.counting?.id, pair?.scheduled.id]
        end(CardActivity.activities.filter { !own.contains($0.id) && Self.isRunningOrPending($0) })
    }

    private func end(_ activities: [CardActivity]) {
        guard !activities.isEmpty else { return }
        send {
            for activity in activities {
                nonisolated(unsafe) let activity = activity // see `sendUpdate`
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
final class BackgroundTime {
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
