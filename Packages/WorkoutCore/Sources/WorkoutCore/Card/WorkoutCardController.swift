import Foundation
import OSLog
import SwiftData

/// Keeps the Lock Screen card equal to the workout in progress, its rest and its walk.
///
/// It looks at the store after every save and countdown change, so the places that start, change or end a workout
/// need no code for the card, and none can be forgotten.
@MainActor
public final class WorkoutCardController {
    private static let logger = Logger(subsystem: "io.github.kartikeya0611.workout", category: "card")

    private let context: ModelContext
    private let rest: RestController
    private let cardio: CardioController
    private let presenter: any WorkoutCardShowing
    /// Waits until a countdown ends. Tests pass their own, so they don't depend on real time.
    private let wait: @MainActor (Duration) async throws -> Void
    /// The refresh waiting to run after a save or a countdown change, if any.
    private var pendingRefresh: Task<Void, Never>?
    /// The refresh waiting for the next running countdown to end, if any.
    private var endRefresh: Task<Void, Never>?
    /// True after a start failed, so it isn't tried again on every change.
    private var hasStartFailed = false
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
            MainActor.assumeIsolated { self?.refreshSoon() }
        }
        refresh()
    }

    /// Makes the card match the workout and the countdowns as they are now.
    public func refresh(now: Date = .now) {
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
        // One normal card never announces, so the notifications do.
        rest.cardGaveBack()
        cardio.cardGaveBack()
        let card = WorkoutCard(workout: workout, rest: rest.latest, cardio: cardio.latest, now: now)
        show(card, workoutID: workout.id)
        refreshWhenACountdownEnds(now: now)
    }

    /// Call when the app comes to the foreground: the only time a card can be started, so one that was
    /// swiped away or failed to start gets another try.
    public func appBecameActive() {
        hasStartFailed = false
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
        refresh()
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

    /// Updates the card of this workout, or starts one if there is none.
    private func show(_ card: WorkoutCard, workoutID: UUID) {
        if let shown = presenter.shown, shown.workoutID == workoutID {
            if shown.card != card { presenter.update(to: card) }
            return
        }
        startIfPossible(card, workoutID: workoutID)
        // Starting removes other cards. If it didn't happen, one from another workout must still go.
        if let shown = presenter.shown, shown.workoutID != workoutID { presenter.endAll() }
    }

    private func startIfPossible(_ card: WorkoutCard, workoutID: UUID) {
        guard presenter.isAllowed, presenter.isAppInForeground, !hasStartFailed else { return }
        do {
            try presenter.start(card, workoutID: workoutID)
        } catch {
            hasStartFailed = true
            Self.logger.error("Starting the card failed: \(String(describing: error), privacy: .public)")
        }
    }
}
