/// Decides whether the Watch app believes the phone is in reach.
///
/// The session can only be asked while the app is on screen. In the background it always answers no, even with
/// the phone nearby. Believing that would add a Watch alert to every rest started on the phone, whose own alert
/// already reaches the wrist.
public struct PhoneReachability {
    /// True until `activated`, so launching never shows "not connected" for a moment.
    public private(set) var isReachable = true
    private let lastKnown: Bool?

    /// `lastKnown` is `isReachable` as saved before the app was closed, or nil if it was never saved.
    public init(lastKnown: Bool?) {
        self.lastKnown = lastKnown
    }

    /// The session became active. In the background, what was last known still counts: if the phone was out of
    /// reach, the Watch may have an alert scheduled that is needed.
    public mutating func activated(sessionReachable: Bool, inBackground: Bool) {
        isReachable = inBackground ? (lastKnown ?? true) : sessionReachable
    }

    /// The session's answer may have changed, or the app came on screen.
    public mutating func sessionChanged(sessionReachable: Bool, inBackground: Bool) {
        guard !inBackground else { return }
        isReachable = sessionReachable
    }

    /// The phone sent a new snapshot. Don't call this for the stored one that is read again at launch.
    ///
    /// In the background this is the only sign that the phone is back. It is an assumption: the system may deliver
    /// a snapshot up to 10 minutes late, and the phone can have left again since.
    public mutating func snapshotArrived(inBackground: Bool) {
        guard inBackground else { return }
        isReachable = true
    }
}
