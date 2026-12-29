import Foundation
import Observation
import OSLog

/// Drives the phone rest countdown: the running `RestTimer`, its copy in `UserDefaults` (so a relaunch
/// mid-rest restores the bar), and the "Rest over" notification for when the phone is locked.
/// The countdown itself is drawn by `RestBar`, which asks the timer for the time left.
///
/// A rest started on the Watch is shown here too, but normally only the Watch announces its end (`AlertPolicy`).
/// A Lock Screen card can take the announcing over from the notification (`EndAnnouncing`).
@Observable @MainActor
public final class RestController: RestHolding, EndAnnouncing {
    private static let storageKey = "restTimer"
    private static let endedKey = "endedRest"
    private static let askedKey = "askedNotificationPermission"
    private static let logger = Logger(subsystem: "io.github.kartikeya0611.workout", category: "workout")

    public private(set) var timer: RestTimer?
    /// The last rest that ran out, until another one starts or a rest is skipped.
    private var ended: RestTimer?
    /// The running rest, or the last one that ran out.
    public var latest: RestTimer? { timer ?? ended }

    /// Whether a card, not the notification, is to announce the end. Nil after `restore`, when it isn't known.
    @ObservationIgnored private var isCardAnnouncing: Bool? = false

    /// Run after every change of the rest, in the order added.
    @ObservationIgnored private var changeListeners: [() -> Void] = []
    /// Whether the Watch can be told about a change right now. Set by `WatchLink`.
    @ObservationIgnored public var isWatchReachable: () -> Bool = { true }

    /// True after the end of the current Watch-owned rest was moved here, whether or not the Watch heard of it.
    @ObservationIgnored private var wasMovedHere = false
    /// True while the Watch couldn't be told of that move. The phone then announces the new end itself.
    @ObservationIgnored private var hasUnconfirmedTimeChange = false

    private let defaults: UserDefaults
    private let notifications: any RestNotifying

    public init(defaults: UserDefaults = .standard, notifications: any RestNotifying) {
        self.defaults = defaults
        self.notifications = notifications
    }

    /// Runs `listener` after every change of the rest, for as long as this controller lives.
    /// The Watch link and the Lock Screen card both follow the rest this way.
    public func addChangeListener(_ listener: @escaping () -> Void) {
        changeListeners.append(listener)
    }

    /// Starts (or restarts) a rest of `seconds` after the set `setID`; `label` says what comes next.
    /// The rest belongs to the phone.
    public func start(seconds: Int, setID: UUID, label: String) {
        guard seconds > 0 else { return }
        replace(with: RestTimer(setID: setID, startedAt: .now, seconds: seconds, nextLabel: label))
    }

    /// Adds or removes time (±15 s buttons).
    public func adjust(by seconds: Int) {
        guard let current = timer else { return }
        if current.owner == .watch {
            wasMovedHere = true
            if !isWatchReachable() { hasUnconfirmedTimeChange = true }
        }
        change(to: current.adding(seconds: seconds, now: .now))
    }

    /// Swaps the running rest for `newTimer`, kept exactly as given, or ends it with nil.
    public func replace(with newTimer: RestTimer?) {
        forgetTimeChange()
        storeEnded(nil)
        change(to: newTimer)
    }

    /// Ends the rest now.
    public func skip() {
        forgetTimeChange()
        storeEnded(nil)
        store(nil)
        isCardAnnouncing = false
        notifications.cancel()
        tellListeners()
    }

    /// Clears a rest that has run out, without touching its "Rest over" notification: that one is due now
    /// (or already shown), and removing it here can beat a slightly late delivery and lose it on a locked phone.
    public func clearEnded() {
        guard let current = timer, current.isFinished(at: .now) else { return }
        forgetTimeChange()
        // Written first, so the rest is never missing from the settings.
        storeEnded(current)
        store(nil)
        isCardAnnouncing = false
        tellListeners()
    }

    /// The Lock Screen card's Skip. The card can still offer it after the rest has run out, and then
    /// the "Rest over" notification must stay (see `clearEnded`).
    public func skipFromCard() {
        guard let timer else { return }
        if timer.isFinished(at: .now) {
            clearEnded()
        } else {
            skip()
        }
    }

    /// The Watch now hears of the current rest from `WatchLink`, so it announces its own rest again and
    /// the phone's stand-in notification goes. One that is already due is left alone.
    public func watchBecameReachable() {
        hasUnconfirmedTimeChange = false
        guard let timer, timer.owner == .watch, !timer.isFinished(at: .now) else { return }
        isCardAnnouncing = false
        notifications.cancel()
    }

    /// Call when sending `missed` to the Watch failed. If its end was moved here, and it is still the current rest,
    /// the Watch doesn't know the new end, so the phone announces it too.
    public func watchMissed(_ missed: RestTimer) {
        guard timer == missed, wasMovedHere, !hasUnconfirmedTimeChange else { return }
        hasUnconfirmedTimeChange = true
        updateNotification(replacing: timer)
    }

    /// Restores a rest that was running when the app was killed. One that ended while the app was away is only
    /// kept as `latest`. (The notification for a rest still running normally stays scheduled with the system.)
    public func restore() {
        isCardAnnouncing = nil
        guard let saved = load(Self.storageKey) else {
            ended = load(Self.endedKey)
            return
        }
        if saved.isFinished(at: .now) {
            storeEnded(saved)
            store(nil)
        } else {
            timer = saved
        }
    }

    // MARK: - EndAnnouncing

    public var phoneAnnouncesAt: Date? { alertTime(at: .now) }

    public var alertTitle: String { "Rest over" }

    public var alertBody: String { latest?.alertBody ?? alertTitle }

    public func cardTookOver() {
        // With nothing to announce, a pending notification is one that is due now, so it stays.
        guard isCardAnnouncing != true, phoneAnnouncesAt != nil else { return }
        isCardAnnouncing = true
        notifications.cancel()
    }

    public func cardGaveBack() {
        guard isCardAnnouncing != false, phoneAnnouncesAt != nil else { return }
        updateNotification(replacing: timer)
    }

    // MARK: - Private

    private func tellListeners() {
        for listener in changeListeners { listener() }
    }

    private func forgetTimeChange() {
        wasMovedHere = false
        hasUnconfirmedTimeChange = false
    }

    /// Makes `newTimer` the current rest, with the notification it needs.
    private func change(to newTimer: RestTimer?) {
        let old = timer
        store(newTimer)
        updateNotification(replacing: old)
        tellListeners()
    }

    /// Keeps `newTimer` in memory and for the next launch.
    private func store(_ newTimer: RestTimer?) {
        timer = newTimer
        save(newTimer, key: Self.storageKey)
    }

    private func storeEnded(_ newEnded: RestTimer?) {
        ended = newEnded
        save(newEnded, key: Self.endedKey)
    }

    private func save(_ value: RestTimer?, key: String) {
        guard let value else {
            defaults.removeObject(forKey: key)
            return
        }
        do {
            defaults.set(try JSONEncoder().encode(value), forKey: key)
        } catch {
            Self.logger.error("Saving the rest timer failed: \(String(describing: error), privacy: .public)")
        }
    }

    private func load(_ key: String) -> RestTimer? {
        guard let data = defaults.data(forKey: key) else { return nil }
        do {
            return try JSONDecoder().decode(RestTimer.self, from: data)
        } catch {
            Self.logger.error("Restoring the rest timer failed: \(String(describing: error), privacy: .public)")
            defaults.removeObject(forKey: key)
            return nil
        }
    }

    private func alertTime(at now: Date) -> Date? {
        // A Watch that missed the time change counts as out of reach, even if it still looks reachable.
        AlertPolicy.alertTime(
            on: .phone, rest: timer, peerReachable: isWatchReachable() && !hasUnconfirmedTimeChange,
            hasUnconfirmedTimeChange: hasUnconfirmedTimeChange, now: now
        )
    }

    /// Schedules the "Rest over" notification if the phone is the one to announce this rest,
    /// otherwise removes the one still pending for `old`, the rest before the change.
    private func updateNotification(replacing old: RestTimer?) {
        let now = Date.now
        isCardAnnouncing = false
        if let timer, let alertTime = alertTime(at: now) {
            askForPermissionOnce()
            notifications.schedule(after: alertTime.timeIntervalSince(now), title: alertTitle, body: timer.alertBody)
        } else if let old, !old.isFinished(at: now) {
            // A finished rest's notification is due now, so it is left alone (see `clearEnded`).
            notifications.cancel()
        }
    }

    /// Asks the first time a rest needs a notification (not at launch), so the question makes sense to the user.
    private func askForPermissionOnce() {
        guard !defaults.bool(forKey: Self.askedKey) else { return }
        defaults.set(true, forKey: Self.askedKey)
        notifications.requestAuthorizationIfNeeded()
    }
}
