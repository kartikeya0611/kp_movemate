import Foundation
import Testing
@testable import WorkoutCore

/// Only copies iOS put in the app's own Documents/Inbox are deleted; files opened in place never are.
struct InboxCleanupTests {
    private let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private var documents: URL { root.appending(path: "Documents") }

    private func makeFile(_ path: String) throws -> URL {
        let url = root.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: url)
        return url
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    @Test func removesACopyInTheInbox() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let copy = try makeFile("Documents/Inbox/muse plan.json")

        try InboxCleanup.removeIfInInbox(copy, documents: documents)

        #expect(!exists(copy))
    }

    @Test(arguments: ["Documents/muse.json", "Documents/InboxOld/muse.json", "Elsewhere/Documents/Inbox/muse.json"])
    func keepsFilesOutsideTheInbox(path: String) throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try makeFile(path)

        try InboxCleanup.removeIfInInbox(file, documents: documents)

        #expect(exists(file))
    }

    @Test func keepsAFileReachedThroughTheInboxPath() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try makeFile("Documents/Inbox/other.json")
        let file = try makeFile("Documents/muse.json")

        try InboxCleanup.removeIfInInbox(documents.appending(path: "Inbox/../muse.json"), documents: documents)

        #expect(exists(file))
    }
}
