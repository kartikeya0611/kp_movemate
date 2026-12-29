import Foundation

/// The notification at a countdown's end ("Rest over", "Walk done"), for when the phone is locked or the app is
/// in the background. A small seam so `RestController` and `CardioController` don't talk to the system directly.
/// Each has its own instance, with at most one notification pending.
@MainActor
public protocol RestNotifying: AnyObject {
    /// Asks for permission to show notifications (the system only ever prompts once).
    func requestAuthorizationIfNeeded()
    /// Replaces this instance's pending notification with one that fires after `interval` seconds.
    func schedule(after interval: TimeInterval, title: String, body: String)
    /// Removes the pending notification.
    func cancel()
}

/// Does nothing. Used by UI tests, which never touch the real notification center.
@MainActor
public final class SilentRestNotifications: RestNotifying {
    public init() {}
    public func requestAuthorizationIfNeeded() {}
    public func schedule(after interval: TimeInterval, title: String, body: String) {}
    public func cancel() {}
}
