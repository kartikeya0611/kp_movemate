import Foundation
import OSLog
import WatchConnectivity
import WatchKit
import WorkoutCore

/// Connects the Watch app to the phone: sends what was done here and passes the phone's snapshots to the store.
/// The rules are in `WatchStore`; this class only does the sending and receiving. The phone's side is `WatchLink`.
///
/// Made in `WorkoutWatchApp.init`, because the system can launch the app in the background to deliver a snapshot.
/// It then lives as long as the app.
///
/// The connection calls the `WCSessionDelegate` methods on a background thread. They are `nonisolated`:
/// each one reads what arrived there, then hops to the main actor.
@MainActor
final class WatchConnection: NSObject, CommandSending {
    private static let transferredKey = "transferredCommandIDs"
    private static let reachableKey = "wasPhoneReachable"
    /// The most time `finishDeliveries` takes. The system allows a background launch only a little.
    private static let deliveryLimit = Duration.seconds(5)

    private let session = WCSession.default
    /// The store owns this object, so it is held weakly here.
    private weak var store: WatchStore?
    /// True once the session is active and the last snapshot received has reached the store.
    private var isActivated = false
    /// True after a failed activation, until the next try.
    private var needsActivation = false
    /// Which commands the system already has for background delivery.
    private var transferred: TransferredCommands

    private var reachability: PhoneReachability

    /// True until the session has activated. See `PhoneReachability`.
    var isPhoneReachable: Bool { reachability.isReachable }

    override init() {
        reachability = PhoneReachability(lastKnown: UserDefaults.standard.object(forKey: Self.reachableKey) as? Bool)
        let savedIDs = UserDefaults.standard.stringArray(forKey: Self.transferredKey) ?? []
        transferred = TransferredCommands(ids: Set(savedIDs.compactMap(UUID.init(uuidString:))))
        super.init()
    }

    /// Connects to the phone and passes everything it sends to `store`. Call once, at launch.
    func start(store: WatchStore) {
        self.store = store
        session.delegate = self
        session.activate()
    }

    /// Call when the app comes on screen: tries again to send what the phone hasn't confirmed.
    func sceneBecameActive() {
        guard isActivated else {
            // Once active, the session does the rest of this method's work.
            retryActivation()
            return
        }
        let wasReachable = isPhoneReachable
        reachabilityChanged()
        // If the phone just came back, the store has sent everything already.
        let isBack = isPhoneReachable && !wasReachable
        if !isBack { store?.resend() }
    }

    /// Tries again if the last activation failed. Does nothing while one is still under way.
    private func retryActivation() {
        guard needsActivation else { return }
        needsActivation = false
        session.activate()
    }

    // MARK: - Sending

    /// Sends the queue in two ways. The background transfer always arrives in the end, even with this app closed;
    /// the live message is quick and brings the answer straight back. The phone applies each command only once.
    func send(_ commands: [WatchCommand]) {
        // If the session isn't active yet, the store sends everything again once it is.
        guard isActivated else { return }
        transferNew(from: commands)
        sendLive(commands)
    }

    /// Hands the commands the system doesn't have yet to `transferUserInfo`, all in one transfer.
    private func transferNew(from queue: [WatchCommand]) {
        let waiting = session.outstandingUserInfoTransfers
            .compactMap { WatchPayload.commands(from: $0.userInfo) }
            .joined()
        let new = transferred.takeNew(from: queue, stillWaiting: Set(waiting.map(\.id)))
        if !new.isEmpty {
            if let payload = encode(new) {
                session.transferUserInfo(payload)
            } else {
                transferred.transferFailed(new)
            }
        }
        saveTransferred()
    }

    private func sendLive(_ commands: [WatchCommand]) {
        guard session.isReachable, let payload = encode(commands) else {
            store?.liveSendFailed(commands, now: .now)
            return
        }
        // `@Sendable` because the connection calls these on a background thread.
        session.sendMessage(payload) { @Sendable [weak self] reply in
            // An empty answer means the phone couldn't apply the commands. They stay in the queue.
            guard !reply.isEmpty else { return }
            self?.receivePayload(reply)
        } errorHandler: { @Sendable [weak self] error in
            Logger.watch.error("Messaging the phone failed: \(String(describing: error), privacy: .public)")
            Task { @MainActor in self?.store?.liveSendFailed(commands, now: .now) }
        }
    }

    /// Nil, and logged, if it fails.
    private func encode(_ commands: [WatchCommand]) -> [String: Any]? {
        do {
            return try WatchPayload.encode(commands)
        } catch {
            Logger.watch.error("Preparing data for the phone failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    private func transferFailed(_ commands: [WatchCommand]) {
        transferred.transferFailed(commands)
        saveTransferred()
    }

    private func saveTransferred() {
        UserDefaults.standard.set(transferred.ids.map(\.uuidString), forKey: Self.transferredKey)
    }

    // MARK: - Receiving

    private func activated(lastSnapshot: WorkoutSnapshot?) {
        // Before the snapshot, so the store decides about its alert knowing whether the phone is in reach.
        reachability.activated(sessionReachable: session.isReachable, inBackground: isInBackground)
        reachabilityUpdated()
        // Before sending, so commands it confirms aren't sent again.
        if let lastSnapshot { store?.receive(lastSnapshot, now: .now) }
        isActivated = true
        store?.resend()
    }

    private var isInBackground: Bool {
        WKApplication.shared().applicationState == .background
    }

    private func reachabilityChanged() {
        guard isActivated else { return } // activating reads it
        reachability.sessionChanged(sessionReachable: session.isReachable, inBackground: isInBackground)
        reachabilityUpdated()
    }

    /// Saves the new state of `reachability` for the next launch and tells the store.
    private func reachabilityUpdated() {
        UserDefaults.standard.set(isPhoneReachable, forKey: Self.reachableKey)
        store?.phoneReachabilityChanged(now: .now)
    }

    /// Takes in a snapshot the phone just sent.
    private func received(_ snapshot: WorkoutSnapshot) {
        store?.receive(snapshot, now: .now)
        let wasReachable = isPhoneReachable
        reachability.snapshotArrived(inBackground: isInBackground)
        if isPhoneReachable != wasReachable { reachabilityUpdated() }
    }

    /// Waits until everything the phone sent has reached the store, and `alerts` has passed any change on to
    /// the system. The app may be suspended as soon as this returns. Gives up after `deliveryLimit`.
    func finishDeliveries(alerts: WatchRestNotifications) async {
        retryActivation()
        let deadline = ContinuousClock.now + Self.deliveryLimit
        // Nothing may be waiting twice in a row, as the last snapshot can still be on its way to the main actor
        // when the session says it has delivered everything.
        var quietChecks = 0
        while quietChecks < 2 {
            guard ContinuousClock.now < deadline else {
                Logger.watch.error("Gave up waiting for the phone's data in the background")
                return
            }
            do {
                try await Task.sleep(for: .milliseconds(200))
            } catch {
                return // the system ended the background time
            }
            let isQuiet = isActivated && !session.hasContentPending && !alerts.isBusy
            quietChecks = isQuiet ? quietChecks + 1 : 0
        }
    }
}

// MARK: - WCSessionDelegate

extension WatchConnection: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: (any Error)?
    ) {
        if let error {
            Logger.watch.error("Connecting to the phone failed: \(String(describing: error), privacy: .public)")
        }
        guard activationState == .activated else {
            Task { @MainActor in needsActivation = true }
            return
        }
        // Empty until the phone has sent one.
        let lastContext = session.receivedApplicationContext
        let lastSnapshot = lastContext.isEmpty ? nil : readSnapshot(from: lastContext)
        Task { @MainActor in activated(lastSnapshot: lastSnapshot) }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in reachabilityChanged() }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        receivePayload(applicationContext)
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        receivePayload(message)
    }

    nonisolated func session(
        _ session: WCSession, didFinish userInfoTransfer: WCSessionUserInfoTransfer, error: (any Error)?
    ) {
        guard let error else { return }
        Logger.watch.error("A background transfer to the phone failed: \(String(describing: error), privacy: .public)")
        guard let commands = WatchPayload.commands(from: userInfoTransfer.userInfo) else { return }
        // Handed over again with the next send, not at once: it would probably fail again.
        Task { @MainActor in transferFailed(commands) }
    }

    /// For snapshots, whichever way they came.
    private nonisolated func receivePayload(_ payload: [String: Any]) {
        guard let snapshot = readSnapshot(from: payload) else { return }
        Task { @MainActor in received(snapshot) }
    }

    /// Nil, and logged, if there is none that can be read.
    private nonisolated func readSnapshot(from payload: [String: Any]) -> WorkoutSnapshot? {
        guard let snapshot = WatchPayload.snapshot(from: payload) else {
            Logger.watch.error("Ignored data from the phone that can't be read")
            return nil
        }
        return snapshot
    }
}
