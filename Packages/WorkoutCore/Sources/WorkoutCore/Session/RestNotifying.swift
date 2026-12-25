import Foundation

/// The "rest is over" notification for when the phone is locked or the app is in the background.
/// A small seam so `RestController` doesn't talk to the system directly.
@MainActor
public protocol RestNotifying: AnyObject {
    /// Asks for permission to show notifications (the system only ever prompts once).
    func requestAuthorizationIfNeeded()
    /// Replaces any pending rest notification with one that fires after `interval` seconds.
    func schedule(after interval: TimeInterval, body: String)
    /// Removes the pending rest notification.
    func cancel()
}

/// Does nothing. Used by UI tests, which never touch the real notification center.
@MainActor
public final class SilentRestNotifications: RestNotifying {
    public init() {}
    public func requestAuthorizationIfNeeded() {}
    public func schedule(after interval: TimeInterval, body: String) {}
    public func cancel() {}
}
