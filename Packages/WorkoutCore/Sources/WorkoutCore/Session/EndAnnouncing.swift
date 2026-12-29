import Foundation

/// A countdown whose end the phone announces with a notification, unless a card with its own alert takes over.
@MainActor
public protocol EndAnnouncing: AnyObject {
    /// When the phone is to announce the end, or nil if nothing is running or the Watch announces it.
    var phoneAnnouncesAt: Date? { get }
    var alertTitle: String { get }
    var alertBody: String { get }
    /// A card will announce the end: cancels the notification.
    func cardTookOver()
    /// No card will: schedules the notification again, if `phoneAnnouncesAt` is set.
    func cardGaveBack()
}
