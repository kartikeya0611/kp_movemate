import Foundation
import Observation
import OSLog
import SwiftData

/// Drives the cardio countdown beside the rest: the running `CardioCountdown`, its copy in `UserDefaults`
/// (so it survives a relaunch), and the "Walk done" notification for when the phone is locked.
///
/// A countdown that ran out is kept as `ended` until its row is ticked, so its minutes can still be logged.
/// A Lock Screen card can take the announcing over from the notification (`EndAnnouncing`).
@Observable @MainActor
public final class CardioController: EndAnnouncing {
    private static let countdownKey = "cardioCountdown"
    private static let endedKey = "endedCardio"
    private static let logger = Logger(subsystem: "io.github.kartikeya0611.workout", category: "workout")

    /// The countdown in progress. It may have run out and not been cleared yet.
    public private(set) var countdown: CardioCountdown?
    /// One that ran out and whose row isn't ticked yet.
    public private(set) var ended: CardioCountdown?
    /// The running countdown, or the one that ran out.
    public var latest: CardioCountdown? { countdown ?? ended }

    /// Whether a card, not the notification, is to announce the end. Nil after `restore`, when it isn't known. Read by tests.
    @ObservationIgnored private(set) var isCardAnnouncing: Bool? = false

    /// Run after every change of the countdown, in the order added.
    @ObservationIgnored private var changeListeners: [() -> Void] = []
    /// The store whose rows are counted, once `follow` was called.
    @ObservationIgnored private var context: ModelContext?

    private let defaults: UserDefaults
    private let notifications: any RestNotifying
    private let rest: RestController

    public init(defaults: UserDefaults = .standard, notifications: any RestNotifying, rest: RestController) {
        self.defaults = defaults
        self.notifications = notifications
        self.rest = rest
    }

    /// Runs `listener` after every change of the countdown, for as long as this controller lives.
    public func addChangeListener(_ listener: @escaping () -> Void) {
        changeListeners.append(listener)
    }

    public func isRunning(at date: Date) -> Bool {
        countdown.map { !$0.isFinished(at: date) } ?? false
    }

    /// Starts counting down the minutes of the row `set`, ending any rest. Does nothing for a row
    /// whose minutes can't be counted (`CardioCountdown.canStart`).
    public func start(_ set: WorkoutSet, at date: Date) {
        guard let minutes = set.durationMinutes, CardioCountdown.canStart(minutes: minutes) else { return }
        rest.skip()
        store(
            countdown: CardioCountdown(
                setID: set.id, startedAt: date, minutes: minutes, exerciseName: set.exercise?.name ?? "Cardio"
            ),
            ended: nil
        )
        updateNotification()
        tellListeners()
    }

    /// Forgets the countdown, running or ended, with its notification. No alert follows.
    public func stop() {
        store(countdown: nil, ended: nil)
        updateNotification()
        tellListeners()
    }

    /// Moves a countdown that has run out to `ended`, without touching its notification: that one is due now
    /// (or already shown), and removing it here could lose it (see `RestController.clearEnded`).
    public func clearEnded(at date: Date) {
        guard let countdown, countdown.isFinished(at: date) else { return }
        store(countdown: nil, ended: countdown)
        isCardAnnouncing = false
        tellListeners()
    }

    /// Restores what was saved when the app was killed. One that ran out while the app was away is `ended`.
    /// (The notification for one still running stays scheduled with the system.)
    public func restore(at date: Date) {
        isCardAnnouncing = nil
        if let saved = load(Self.countdownKey) {
            if saved.isFinished(at: date) {
                store(countdown: nil, ended: saved)
            } else {
                countdown = saved
            }
        } else {
            ended = load(Self.endedKey)
        }
    }

    /// Ends the countdown when its row stops waiting for a tick (ticked, deleted, or its workout finished
    /// or discarded): checks now and after every save, so no screen has to remember to.
    public func follow(_ context: ModelContext) {
        self.context = context
        // No queue, so this runs inside `save`. The main context saves on the main actor.
        // The observer is never removed: the controller lives as long as the app.
        NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: context, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?.settle() }
        }
        settle()
    }

    /// The countdown, running or ended, whose row in `workout` is still unticked.
    public func unlogged(in workout: Workout) -> CardioCountdown? {
        guard let current = countdown ?? ended,
              workout.sets.contains(where: { $0.id == current.setID && !$0.isCompleted })
        else { return nil }
        return current
    }

    /// The minutes to log for `set` at `date`, or nil if there is no countdown for it or it has only just
    /// started. Once it has ended, minutes typed in the row win.
    public func minutesToLog(for set: WorkoutSet, at date: Date) -> Double? {
        guard let current = countdown ?? ended, current.setID == set.id else { return nil }
        if current.isFinished(at: date) { return set.durationMinutes ?? current.minutes }
        return current.minutesDone(at: date)
    }

    /// Ticks the unlogged row of `workout` with `minutes`, then ends the countdown. Does nothing when there is
    /// no such row. The tick is at `now`, but no later than the countdown's end: a workout finished long after
    /// its walk then ends with the walk (see `WorkoutSession.finish`).
    public func logUnlogged(in workout: Workout, minutes: Double, at now: Date, context: ModelContext) throws {
        guard let current = unlogged(in: workout),
              let row = workout.sets.first(where: { $0.id == current.setID })
        else { return }
        try WorkoutSession.tickCardio(row, minutes: minutes, at: min(now, current.endsAt), in: context)
        stop()
    }

    // MARK: - EndAnnouncing

    public var phoneAnnouncesAt: Date? {
        guard let countdown, !countdown.isFinished(at: .now) else { return nil }
        return countdown.endsAt
    }

    public var alertTitle: String { latest?.doneTitle ?? "Cardio done" }

    public var alertBody: String { latest?.alertBody ?? "" }

    public func cardTookOver() {
        // With nothing to announce, a pending notification is one that is due now, so it stays.
        guard isCardAnnouncing != true, phoneAnnouncesAt != nil else { return }
        isCardAnnouncing = true
        notifications.cancel()
    }

    public func cardGaveBack() {
        // The time is read once: if the walk ended in between, its due alert must not be cancelled.
        let now = Date.now
        guard isCardAnnouncing != false, let countdown, !countdown.isFinished(at: now) else { return }
        schedule(countdown, now: now)
    }

    // MARK: - Private

    private func settle() {
        guard let context, let id = (countdown ?? ended)?.setID else { return }
        var descriptor = FetchDescriptor<WorkoutSet>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        do {
            let row = try context.fetch(descriptor).first
            if let row, !row.isCompleted, row.workout?.finishedAt == nil { return }
            stop()
        } catch {
            // Nothing is known about the row, so the countdown and its alert stay.
            Self.logger.error("Reading the row for the cardio countdown failed: \(String(describing: error), privacy: .public)")
        }
    }

    private func tellListeners() {
        for listener in changeListeners { listener() }
    }

    /// Schedules or cancels the "Walk done" notification: pending at the end of a running countdown, gone
    /// otherwise. Not for one that has just run out (see `clearEnded`). Apart from this, only `cardTookOver`
    /// cancels it.
    private func updateNotification() {
        let now = Date.now
        guard let countdown, !countdown.isFinished(at: now) else {
            isCardAnnouncing = false
            notifications.cancel()
            return
        }
        schedule(countdown, now: now)
    }

    /// Hands the end of `countdown`, which runs at `now`, to the notification.
    private func schedule(_ countdown: CardioCountdown, now: Date) {
        isCardAnnouncing = false
        // Asks only the first time; the system remembers the answer.
        notifications.requestAuthorizationIfNeeded()
        notifications.schedule(
            after: countdown.endsAt.timeIntervalSince(now), title: countdown.doneTitle, body: countdown.alertBody
        )
    }

    /// Keeps both in memory and for the next launch. `ended` is written first, so a countdown moving there
    /// is never missing from the settings.
    private func store(countdown newCountdown: CardioCountdown?, ended newEnded: CardioCountdown?) {
        ended = newEnded
        save(newEnded, key: Self.endedKey)
        countdown = newCountdown
        save(newCountdown, key: Self.countdownKey)
    }

    private func save(_ value: CardioCountdown?, key: String) {
        guard let value else {
            defaults.removeObject(forKey: key)
            return
        }
        do {
            defaults.set(try JSONEncoder().encode(value), forKey: key)
        } catch {
            Self.logger.error("Saving the cardio countdown failed: \(String(describing: error), privacy: .public)")
        }
    }

    private func load(_ key: String) -> CardioCountdown? {
        guard let data = defaults.data(forKey: key) else { return nil }
        do {
            return try JSONDecoder().decode(CardioCountdown.self, from: data)
        } catch {
            Self.logger.error("Restoring the cardio countdown failed: \(String(describing: error), privacy: .public)")
            defaults.removeObject(forKey: key)
            return nil
        }
    }
}
