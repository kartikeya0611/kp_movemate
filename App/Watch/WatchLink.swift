import Foundation
import OSLog
import SwiftData
import WatchConnectivity
import WorkoutCore

/// Connects the phone to the Watch app: sends the workout and the rest whenever they change, and applies what
/// was done on the Watch. The rules are in `PhoneSync`; this class only does the sending and receiving.
///
/// Made in `WorkoutApp.init`, because a message from the Watch can launch the app in the background,
/// where there is no screen. It then lives as long as the app.
///
/// The connection calls the `WCSessionDelegate` methods on a background thread. They are `nonisolated`:
/// each one reads what arrived there, then hops to the main actor.
@MainActor
final class WatchLink: NSObject {
    /// Changes closer together than this are sent as one.
    private static let sendDelay = Duration.milliseconds(300)

    private let context: ModelContext
    private let rest: RestController
    private let sync: PhoneSync
    private let session = WCSession.default
    /// The send waiting for `sendDelay` to pass, if any.
    private var pendingSend: Task<Void, Never>?

    init(container: ModelContainer, rest: RestController) {
        context = container.mainContext
        self.rest = rest
        sync = PhoneSync(context: container.mainContext, rest: rest, defaults: .standard)
        super.init()
    }

    /// Starts following the workout and connects to the Watch. Call once, after the rest has been restored.
    func start() {
        rest.isWatchReachable = { [weak self] in self?.isReachable ?? false }
        rest.onChange = { [weak self] in self?.storeChanged() }
        // No queue, so this runs inside `save`, before a later save can remove the rows it needs to see.
        // The main context saves on the main actor. The observer is never removed: the link lives as long as the app.
        NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: context, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?.storeChanged() }
        }

        // Notes changes from just before the app was last closed, before any Watch command can arrive.
        // The snapshot itself is sent once the session is active.
        _ = makeCurrentSnapshot()

        session.delegate = self
        session.activate()
    }

    // MARK: - Sending

    private var isReachable: Bool {
        session.activationState == .activated && session.isReachable
    }

    /// Runs after every save and rest change. `PhoneSync` must see each one at once; only the sending waits.
    private func storeChanged() {
        do {
            guard let snapshot = try sync.storeChanged(now: .now) else { return }
            sendSoon(snapshot)
        } catch {
            Logger.workout.error("Reading the workout for the Watch failed: \(String(describing: error), privacy: .public)")
        }
    }

    private func sendSoon(_ snapshot: WorkoutSnapshot) {
        pendingSend?.cancel()
        pendingSend = Task {
            do {
                try await Task.sleep(for: Self.sendDelay)
            } catch {
                return // a newer snapshot replaced this one
            }
            send(snapshot)
        }
    }

    private func sendCurrentSnapshot() {
        guard let snapshot = makeCurrentSnapshot() else { return }
        send(snapshot)
    }

    private func makeCurrentSnapshot() -> WorkoutSnapshot? {
        do {
            return try sync.currentSnapshot(now: .now)
        } catch {
            Logger.workout.error("Reading the workout for the Watch failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    /// Sends `snapshot`, the newest one, in place of any still waiting. The application context reaches the Watch
    /// app whenever it next runs; the live message shows the change at once if it is running now.
    /// Pass `live: false` when the Watch gets the snapshot as an answer anyway.
    private func send(_ snapshot: WorkoutSnapshot, live: Bool = true) {
        pendingSend?.cancel()
        pendingSend = nil
        // Not sent now? Then it is once the session is active or the Watch app installed (see the delegate methods).
        guard session.activationState == .activated, session.isWatchAppInstalled else { return }
        do {
            let payload = try WatchPayload.encode(snapshot)
            if live, session.isReachable {
                // `@Sendable` because the connection calls this on a background thread.
                session.sendMessage(payload, replyHandler: nil) { @Sendable error in
                    Logger.workout.error("Messaging the Watch failed: \(String(describing: error), privacy: .public)")
                }
            }
            try session.updateApplicationContext(payload)
        } catch {
            Logger.workout.error("Sending to the Watch failed: \(String(describing: error), privacy: .public)")
        }
    }

    // MARK: - Receiving

    /// Applies `commands`. Returns the snapshot that confirms them, or nil if they couldn't be applied;
    /// the Watch then keeps them and tries again.
    private func apply(_ commands: [WatchCommand]) -> WorkoutSnapshot? {
        do {
            return try sync.receive(commands, now: .now)
        } catch {
            Logger.workout.error("Applying the Watch's changes failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    /// Applies commands that came without wanting an answer.
    private func receive(_ commands: [WatchCommand]) {
        guard let snapshot = apply(commands) else { return }
        send(snapshot)
    }

    /// Applies commands from a message and returns the answer: the new snapshot, or an empty one, which
    /// the Watch ignores, when there is nothing to confirm.
    private func reply(to commands: [WatchCommand]) -> [String: Any] {
        guard let snapshot = apply(commands) else { return [:] }
        // Also left as the application context, in case the answer gets lost.
        send(snapshot, live: false)
        do {
            return try WatchPayload.encode(snapshot)
        } catch {
            Logger.workout.error("Answering the Watch failed: \(String(describing: error), privacy: .public)")
            return [:]
        }
    }

    private func reachabilityChanged() {
        guard isReachable else { return }
        rest.watchBecameReachable()
        sendCurrentSnapshot()
    }
}

// MARK: - WCSessionDelegate

extension WatchLink: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: (any Error)?
    ) {
        if let error {
            Logger.workout.error("Connecting to the Watch failed: \(String(describing: error), privacy: .public)")
        }
        guard activationState == .activated else { return }
        Task { @MainActor in
            sendCurrentSnapshot()
            if isReachable { rest.watchBecameReachable() }
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    /// The user switched to another Watch: connect to that one.
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    /// The Watch app may just have been installed, and nothing was sent before that.
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in sendCurrentSnapshot() }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in reachabilityChanged() }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        receivePayload(message)
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        receivePayload(userInfo)
    }

    nonisolated func session(
        _ session: WCSession, didReceiveMessage message: [String: Any],
        replyHandler: @escaping ([String: Any]) -> Void
    ) {
        guard let commands = WatchPayload.commands(from: message) else {
            Logger.workout.error("Ignored a message from the Watch that can't be read")
            replyHandler([:])
            return
        }
        // Safe to hand over: this method doesn't use the handler again, and Apple doesn't tie it to a thread.
        // The compiler can't know that, because the system declares it without `@Sendable`.
        nonisolated(unsafe) let replyHandler = replyHandler
        Task { @MainActor in replyHandler(reply(to: commands)) }
    }

    /// For what arrives without wanting an answer.
    private nonisolated func receivePayload(_ payload: [String: Any]) {
        guard let commands = WatchPayload.commands(from: payload) else {
            Logger.workout.error("Ignored data from the Watch that can't be read")
            return
        }
        Task { @MainActor in receive(commands) }
    }
}
