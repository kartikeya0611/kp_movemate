import Foundation

/// Remembers which commands the Watch has already handed to the system for background delivery.
///
/// `WatchStore` sends its whole unconfirmed queue every time, but the system keeps and delivers each transfer
/// by itself, even after the app is closed. Handing the same command over again would only pile up copies.
public struct TransferredCommands {
    /// Commands handed over and not confirmed yet. Save these, so a relaunch doesn't hand them over again.
    public private(set) var ids: Set<UUID>

    public init(ids: Set<UUID> = []) {
        self.ids = ids
    }

    /// The commands in `queue` that still have to be handed over; they count as handed over from now on.
    ///
    /// `queue` is every unconfirmed command, so ids that are no longer in it are forgotten. `stillWaiting` is what
    /// the system says it hasn't delivered yet: it covers an app that was closed before it could save `ids`.
    public mutating func takeNew(from queue: [WatchCommand], stillWaiting: Set<UUID>) -> [WatchCommand] {
        let handedOver = ids.union(stillWaiting)
        ids = Set(queue.map(\.id))
        return queue.filter { !handedOver.contains($0.id) }
    }

    /// The system gave up on `commands`, so they may be handed over again.
    public mutating func transferFailed(_ commands: [WatchCommand]) {
        ids.subtract(commands.map(\.id))
    }
}
