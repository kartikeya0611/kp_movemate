import Foundation

/// When a sender can't share a file in place, iOS copies it into the app's Documents/Inbox first.
/// The app keeps nothing there, so the copy is deleted once it has been read.
public enum InboxCleanup {
    /// Deletes `url` only if it lies inside `documents`/Inbox. A file opened in place is left alone.
    public static func removeIfInInbox(_ url: URL, documents: URL = .documentsDirectory) throws {
        // Resolving makes "/var/…" and "/private/var/…", or a "..", compare as the same place.
        let inbox = documents.appending(path: "Inbox").resolvingSymlinksInPath().pathComponents
        let file = url.resolvingSymlinksInPath().standardizedFileURL.pathComponents
        guard file.count > inbox.count, file.starts(with: inbox) else { return }
        try FileManager.default.removeItem(at: url)
    }
}
