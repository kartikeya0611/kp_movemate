import Foundation
import OSLog
import SwiftData

/// Keeps the Lock Screen card equal to the workout in progress, its rest and its walk.
///
/// It looks at the store after every save and countdown change, so the places that start, change or end a workout
/// need no code for the card, and none can be forgotten.
///
/// It also decides who announces the end of a countdown: a pair of cards (`CardPair`) whenever one can be started,
/// otherwise the notification beside one normal card. The notification is always scheduled before a pair is
/// touched and cancelled only once a new one is set, so being closed halfway can mean two alerts, never none.
@MainActor
public final class WorkoutCardController {
    private static let logger = Logger(subsystem: "io.github.kartikeya0611.workout", category: "card")

    private let context: ModelContext
    private let rest: RestController
    private let cardio: CardioController
    private let presenter: any WorkoutCardShowing
    /// Waits until a countdown ends. Tests pass their own, so they don't depend on real time.
    private let wait: @MainActor (Duration) async throws -> Void
    /// A pair isn't worth starting for less than this many seconds.
    private static let shortestPair: TimeInterval = 5

    /// The refresh waiting to run after a save or a countdown change, if any.
    private var pendingRefresh: Task<Void, Never>?
    /// The refresh waiting for the next running countdown to end, if any.
    private var endRefresh: Task<Void, Never>?
    /// True after a start failed, so it isn't tried again on every change.
    private var hasStartFailed = false
    /// The same for a pair. One normal card may still be started then.
    private var hasPairFailed = false
    /// Whether a card may be left on screen even if `presenter` shows none: the system ends a card after 8 hours but
    /// leaves it on the Lock Screen. True at launch, because the last run may have left one.
    private var mayHaveLeftover = true

    public init(
        context: ModelContext, rest: RestController, cardio: CardioController, presenter: any WorkoutCardShowing,
        wait: @escaping @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.context = context
        self.rest = rest
        self.cardio = cardio
        self.presenter = presenter
        self.wait = wait
    }

    /// Starts following the workout and the countdowns. Call once, after they have been restored.
    public func start() {
        rest.addChangeListener { [weak self] in self?.refreshSoon() }
        cardio.addChangeListener { [weak self] in self?.refreshSoon() }
        // No queue, so this runs inside `save`. The main context saves on the main actor.
        // The observer is never removed: the controller lives as long as the app.
        NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: context, queue: nil) { [weak self] _ in
            // Notifications go by the context's address. In tests a freed context's address can be used again by
            // another store's, which may save off the main actor. The controller keeps its context alive, so if it
            // is gone, this isn't its save. In the app the main context is never freed.
            guard let self else { return }
            MainActor.assumeIsolated { self.refreshSoon() }
        }
        refresh()
    }

    /// Makes the card match the workout and the countdowns as they are now.
    public func refresh(now: Date = .now) {
        refresh(now: now, isRunningSkip: false)
    }

    /// `isRunningSkip` is true inside the card's Skip button, when a card can be started from the background too.
    private func refresh(now: Date, isRunningSkip: Bool) {
        let workout: WorkoutSnapshot.Info?
        do {
            workout = try WorkoutSession.unfinished(in: context).map(SnapshotBuilder.info)
        } catch {
            // Nothing is known about the workout, so the card stays as it is.
            Self.logger.error("Reading the workout for the card failed: \(String(describing: error), privacy: .public)")
            return
        }

        guard let workout else {
            if presenter.shown != nil || mayHaveLeftover { presenter.endAll() }
            mayHaveLeftover = false
            endRefresh?.cancel()
            endRefresh = nil
            return
        }
        mayHaveLeftover = true
        showCard(of: workout, now: now, canStart: presenter.isAllowed && (presenter.isAppInForeground || isRunningSkip))
        refreshWhenACountdownEnds(now: now)
    }

    /// Call when the app comes to the foreground: the only time a card can be started, so one that was
    /// swiped away or failed to start gets another try.
    public func appBecameActive() {
        hasStartFailed = false
        hasPairFailed = false
        refresh()
    }

    /// Call when the user swiped the card away. It comes back at once if the app is on screen.
    public func cardWasDismissed() {
        refresh()
    }

    /// The card's Skip button. Returns once the system has the new card, because the app may be paused right after.
    public func skipRest() async {
        rest.skipFromCard()
        pendingRefresh?.cancel()
        pendingRefresh = nil
        refresh(now: .now, isRunningSkip: true)
        await presenter.waitForChanges()
    }

    /// For tests: returns once the refresh caused by the latest changes has run.
    func waitForPendingRefresh() async {
        await pendingRefresh?.value
    }

    /// For tests: returns once the refresh planned for the end of a countdown has run.
    func waitForCountdownEnd() async {
        await endRefresh?.value
    }

    // MARK: - Private

    /// Refreshes once the current work on the main actor is done, so a tick and the rest it starts
    /// become one update.
    private func refreshSoon() {
        guard pendingRefresh == nil else { return }
        pendingRefresh = Task { [weak self] in
            // Cancelled by `skipRest`, which has refreshed already.
            guard !Task.isCancelled, let self else { return }
            pendingRefresh = nil
            refresh()
        }
    }

    /// Plans one more refresh for when the next running countdown ends, so the card changes even if no screen
    /// clears it. With the phone locked the app is usually paused by then, and the card changes the next time
    /// the app runs.
    private func refreshWhenACountdownEnds(now: Date) {
        endRefresh?.cancel()
        endRefresh = nil
        let ends = [rest.timer?.endsAt, cardio.countdown?.endsAt]
        guard let end = ends.compactMap(\.self).filter({ $0 > now }).min() else { return }
        endRefresh = Task { [weak self, wait] in
            do {
                try await wait(.seconds(end.timeIntervalSince(now)))
            } catch {
                return // a countdown changed or the workout ended
            }
            guard !Task.isCancelled, let self else { return }
            endRefresh = nil
            // Never before the end, even if the wait came back a moment early.
            refresh(now: max(.now, end))
        }
    }

    /// Puts the right card or pair on screen, and makes sure whatever is running gets announced.
    private func showCard(of workout: WorkoutSnapshot.Info, now: Date, canStart: Bool) {
        func card(at date: Date) -> WorkoutCard {
            WorkoutCard(workout: workout, rest: rest.latest, cardio: cardio.latest, now: date)
        }
        // One that has run out by `now` is left alone: its alert is due or has been given.
        let isResting = rest.timer.map { !$0.isFinished(at: now) } ?? false
        let isWalking = cardio.isRunning(at: now)
        // A pair can only announce the countdown on the card, which is the walk if both run.
        if isResting, isWalking { rest.cardGaveBack() }
        let counting: (any EndAnnouncing)? = isWalking ? cardio : isResting ? rest : nil

        let shown = presenter.shown.flatMap { $0.workoutID == workout.id ? $0 : nil }
        let shownPair = shown?.pair.flatMap { $0.endsAt > now ? $0 : nil }

        if let counting, let end = counting.phoneAnnouncesAt {
            let after = card(at: end)
            let wanted = CardPair(
                counting: card(at: now), after: after, endsAt: end, alertTitle: counting.alertTitle,
                alertBody: isWalking ? counting.alertBody : Self.restAlertBody(for: after.message)
            )
            let hasTimeForPair = end.timeIntervalSince(now) >= Self.shortestPair
            let canStartPair = canStart && !hasStartFailed && !hasPairFailed && hasTimeForPair
            // A swiped away counting card is only worth a new pair if one can be started.
            let isRight = shownPair == wanted && (shown?.isCountingVisible == true || !canStartPair)
            // Just before the end, an alert that is set is worth more than the right numbers. The end corrects them.
            let isAlmostOver = shownPair?.endsAt == end && !hasTimeForPair
            if isRight || isAlmostOver {
                counting.cardTookOver()
                return
            }
            if canStartPair {
                counting.cardGaveBack()
                if startPair(wanted, workoutID: workout.id) {
                    counting.cardTookOver()
                    return
                }
            }
        }

        counting?.cardGaveBack()
        let wanted = card(at: now)
        // The phone stopped announcing: the Watch came into reach, or the end has come since `now`. The pair stays,
        // because two alerts are better than none.
        if let shownPair, shownPair.endsAt == wanted.rest?.endsAt, counting?.phoneAnnouncesAt == nil { return }
        showOneCard(wanted, workoutID: workout.id, now: now, canStart: canStart)
    }

    /// The alert names the set on its card. The rest's own label is from when it started, and the next set may
    /// have changed since.
    private static func restAlertBody(for message: WorkoutCard.Message) -> String {
        switch message {
        case let .next(_, label): "next: \(label)"
        case .allDone, .noExercises: "Rest over"
        }
    }

    /// Updates the normal card of this workout, or starts one if there is none.
    private func showOneCard(_ card: WorkoutCard, workoutID: UUID, now: Date, canStart: Bool) {
        if let shown = presenter.shown, shown.workoutID == workoutID {
            guard let pair = shown.pair else {
                if shown.card != card { presenter.update(to: card) }
                return
            }
            // From its end on, a pair is one normal card.
            if pair.endsAt <= now {
                if pair.after != card { presenter.update(to: card) }
                return
            }
            // A pair can't be changed, so it goes even if nothing can take its place.
            presenter.endAll()
        }
        if canStart, !hasStartFailed { start(card, workoutID: workoutID) }
        // Starting removes other cards. If it didn't happen, one from another workout must still go.
        if let shown = presenter.shown, shown.workoutID != workoutID { presenter.endAll() }
    }

    private func start(_ card: WorkoutCard, workoutID: UUID) {
        do {
            try presenter.start(card, workoutID: workoutID)
        } catch {
            hasStartFailed = true
            Self.logger.error("Starting the card failed: \(String(describing: error), privacy: .public)")
        }
    }

    /// Whether it worked. If not, the cards on screen are as they were.
    private func startPair(_ pair: CardPair, workoutID: UUID) -> Bool {
        do {
            try presenter.startPair(pair, workoutID: workoutID)
            return true
        } catch {
            hasPairFailed = true
            Self.logger.error("Starting the pair of cards failed: \(String(describing: error), privacy: .public)")
            return false
        }
    }
}
