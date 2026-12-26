import Foundation

/// Whether an inbox is connected, and whether the user shares with Muse through it.
public enum MuseConnectionState: Sendable, Equatable {
    case notSetUp, on, off
}

/// Why the inbox isn't up to date, as far as the user should know.
public enum SendingProblem: Sendable, Equatable {
    /// The inbox doesn't accept the key. Only a new key helps.
    case keyRefused
    /// Nothing has got through since then.
    case notSent(since: Date)
    /// The inbox answered, but the phone couldn't keep its address and key. Only when connecting.
    case addressNotSaved
}

extension MuseMemory {
    /// A failure the user can't do much about is only shown after this long.
    private static let quietTime: TimeInterval = 24 * 60 * 60

    /// The state at launch, and whether a saved address must be deleted: the Keychain keeps it when the app is
    /// deleted, but this memory goes. After a new install the user must connect again before anything is shared.
    public func connectionState(
        hasSavedAddress: Bool
    ) -> (state: MuseConnectionState, deleteSavedAddress: Bool) {
        guard wasConnected else { return (.notSetUp, hasSavedAddress) }
        guard hasSavedAddress else { return (.notSetUp, false) }
        return (isOn ? .on : .off, false)
    }

    /// The problem to show: a refused key at once, and something unsent after a day. None while switched off.
    public func sendingProblem(at now: Date) -> SendingProblem? {
        guard isOn else { return nil }
        if keyIsRefused { return .keyRefused }
        guard let unsentSince, now.timeIntervalSince(unsentSince) >= Self.quietTime else { return nil }
        return .notSent(since: unsentSince)
    }

    /// Whether a saved change is worth a sync. A refused key is only tried again when the app is opened.
    public var sendsChanges: Bool { isOn && !keyIsRefused }

    /// Whether to try again by itself: the last sync failed, and not because of the key.
    public var shouldRetry: Bool { sendsChanges && failingSince != nil }
}
