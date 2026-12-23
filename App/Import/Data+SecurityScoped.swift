import Foundation

extension Data {
    /// Reads a file that may be outside the app's sandbox (picked in Files, or opened from another app).
    /// Access to such a file has to be opened before reading and closed afterwards.
    init(contentsOfSecurityScoped url: URL) throws {
        // False for a file that needs no permission, such as one already inside the app's own folders.
        let accessing = url.startAccessingSecurityScopedResource()
        defer {
            if accessing { url.stopAccessingSecurityScopedResource() }
        }
        try self.init(contentsOf: url)
    }
}
