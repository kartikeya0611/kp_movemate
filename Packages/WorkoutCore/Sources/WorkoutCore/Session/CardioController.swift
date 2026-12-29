import Foundation
import Observation
import OSLog
import SwiftData

/// Drives the cardio countdown beside the rest: the running `CardioCountdown`, its copy in `UserDefaults`
/// (so it survives a relaunch), and the "Walk done" notification for when the phone is locked.
///
/// Every countdown that ran out is kept until its row is ticked or deleted, or the workout ends, so its minutes
/// can still be logged.
/// A Lock Screen card can take the announcing over from the notification (`EndAnnouncing`).
@Observable @MainActor
public final class CardioController: EndAnnouncing {
    static let countdownKey = "cardioCountdown"
    static let endedKey = "endedCardio"
    private static let logger = Logger(subsystem: "io.github.kartikeya0611.workout", category: "workout")

    /// The countdown in progress. It may have run out and not been cleared yet.
    public private(set) var countdown: CardioCountdown?
    /// Those that ran out and whose rows aren't ticked yet, in the order they ended. At most one per row.
    private var allEnded: [CardioCountdown] = []
    /// The last of those.
    public var ended: CardioCountdown? { allEnded.last }
    /// Every countdown whose row isn't ticked yet: the ended ones, then the running one.
    public var unticked: [CardioCountdown] { allEnded + [countdown].compactMap(\.self) }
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

    /// Whether the countdown of the row `set` ran out and the row isn't ticked yet. It can't be started again
    /// until then, because that would forget the finished walk.
    public func hasEnded(_ set: WorkoutSet) -> Bool {
        allEnded.contains { $0.setID == set.id }
    }

    /// Starts counting down the minutes of the row `set`, ending any rest. Does nothing for a row
    /// whose minutes can't be counted (`CardioCountdown.canStart`), or whose countdown has ended (`hasEnded`).
    public func start(_ set: WorkoutSet, at date: Date) {
        // One that ran out a moment ago, and that no screen has cleared yet, is kept too.
        clearEnded(at: date)
        guard let minutes = set.durationMinutes, CardioCountdown.canStart(minutes: minutes), !hasEnded(set) else { return }
        rest.skip()
        store(
            countdown: CardioCountdown(
                setID: set.id, startedAt: date, minutes: minutes, exerciseName: set.exercise?.name ?? "Cardio"
            ),
            allEnded: allEnded
        )
        updateNotification()
        tellListeners()
    }

    /// Forgets the countdown on the workout screen, with its notification. No alert follows. The ended ones stay.
    public func cancel() {
        guard countdown != nil else { return }
        store(countdown: nil, allEnded: allEnded)
        updateNotification()
        tellListeners()
    }

    /// Forgets every countdown, running or ended, for when the workout ends. No alert follows.
    public func stop() {
        store(countdown: nil, allEnded: [])
        updateNotification()
        tellListeners()
    }

    /// Moves a countdown that has run out to the ended ones, without touching its notification: that one is due now
    /// (or already shown), and removing it here could lose it (see `RestController.clearEnded`).
    public func clearEnded(at date: Date) {
        guard let countdown, countdown.isFinished(at: date) else { return }
        store(countdown: nil, allEnded: allEnded(with: countdown))
        isCardAnnouncing = false
        tellListeners()
    }

    /// Restores what was saved when the app was killed. One that ran out while the app was away counts as ended.
    /// (The notification for one still running stays scheduled with the system.)
    public func restore(at date: Date) {
        isCardAnnouncing = nil
        allEnded = load([CardioCountdown].self, key: Self.endedKey) ?? []
        guard let saved = load(CardioCountdown.self, key: Self.countdownKey) else { return }
        if saved.isFinished(at: date) {
            store(countdown: nil, allEnded: allEnded(with: saved))
        } else {
            countdown = saved
        }
    }

    /// Forgets a countdown when its row stops waiting for a tick (ticked, deleted, or its workout finished
    /// or discarded): checks now and after every save, so no screen has to remember to.
    public func follow(_ context: ModelContext) {
        self.context = context
        // No queue, so this runs inside `save`. The main context saves on the main actor.
        // The observer is never removed: the controller lives as long as the app.
        NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: context, queue: nil) { [weak self] _ in
            // In tests this can be another store's save, off the main actor: see `WorkoutCardController.start`.
            guard let self else { return }
            MainActor.assumeIsolated { self.settle() }
        }
        settle()
    }

    /// The countdowns whose rows in `workout` are still unticked: the ended ones first, then the running one.
    public func unlogged(in workout: Workout) -> [CardioCountdown] {
        unticked.filter { countdown in
            workout.sets.contains { $0.id == countdown.setID && !$0.isCompleted }
        }
    }

    /// The minutes to log for `set` at `date`, or nil if there is no countdown for it or it has only just
    /// started. Once it has ended, minutes typed in the row win.
    public func minutesToLog(for set: WorkoutSet, at date: Date) -> Double? {
        guard let current = unticked.first(where: { $0.setID == set.id }) else { return nil }
        if current.isFinished(at: date) { return set.durationMinutes ?? current.minutes }
        return current.minutesDone(at: date)
    }

    /// Ticks the row of `unlogged` in `workout` with `minutes`, then forgets that countdown. Does nothing when it
    /// isn't one of `unlogged(in:)`. The tick is at `now`, but no later than the countdown's end: a workout finished
    /// long after its walk then ends with the walk (see `WorkoutSession.finish`).
    public func log(
        _ unlogged: CardioCountdown, in workout: Workout, minutes: Double, at now: Date, context: ModelContext
    ) throws {
        guard self.unlogged(in: workout).contains(unlogged),
              let row = workout.sets.first(where: { $0.id == unlogged.setID })
        else { return }
        try WorkoutSession.tickCardio(row, minutes: minutes, at: min(now, unlogged.endsAt), in: context)
        forget([unlogged.setID])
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
        guard let context else { return }
        let ids = unticked.map(\.setID)
        guard !ids.isEmpty else { return }
        do {
            let rows = try context.fetch(FetchDescriptor<WorkoutSet>(predicate: #Predicate { ids.contains($0.id) }))
            let waiting = rows.filter { !$0.isCompleted && $0.workout?.finishedAt == nil }.map(\.id)
            forget(Set(ids).subtracting(waiting))
        } catch {
            // Nothing is known about the rows, so the countdowns and the alert stay.
            Self.logger.error("Reading the rows for the cardio countdowns failed: \(String(describing: error), privacy: .public)")
        }
    }

    /// Forgets the countdowns of the rows `setIDs`. The notification goes too, unless another countdown needs it: one
    /// still running, or, when none was, one that has ended. The alert of that one can be due now.
    private func forget(_ setIDs: Set<UUID>) {
        guard unticked.contains(where: { setIDs.contains($0.setID) }) else { return }
        let wasCounting = countdown != nil
        let kept = countdown.flatMap { setIDs.contains($0.setID) ? nil : $0 }
        store(countdown: kept, allEnded: allEnded.filter { !setIDs.contains($0.setID) })
        if kept == nil, wasCounting || allEnded.isEmpty { updateNotification() }
        tellListeners()
    }

    /// The ended countdowns once `countdown` is one of them. It may be there already, if the app was closed while
    /// it was being moved.
    private func allEnded(with countdown: CardioCountdown) -> [CardioCountdown] {
        allEnded.filter { $0.setID != countdown.setID } + [countdown]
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

    /// Keeps both in memory and for the next launch. The ended ones are written first, so a countdown moving there
    /// is never missing from the settings.
    private func store(countdown newCountdown: CardioCountdown?, allEnded newEnded: [CardioCountdown]) {
        allEnded = newEnded
        save(newEnded.isEmpty ? nil : newEnded, key: Self.endedKey)
        countdown = newCountdown
        save(newCountdown, key: Self.countdownKey)
    }

    private func save(_ value: (some Encodable)?, key: String) {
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

    private func load<Value: Decodable>(_ type: Value.Type, key: String) -> Value? {
        guard let data = defaults.data(forKey: key) else { return nil }
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            Self.logger.error("Restoring the cardio countdown failed: \(String(describing: error), privacy: .public)")
            defaults.removeObject(forKey: key)
            return nil
        }
    }
}
