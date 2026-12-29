import Foundation

/// When the files of a folder without a usable backup are worth reading again. Reading can mean downloading, also files of
/// other apps, so they aren't read each time the folder is looked at.
public struct UnusableFiles: Sendable {
    /// How many looks are left out at most before a file that couldn't be opened is tried again.
    private static let longestPause = 9

    /// The files as they were when they were last read, by name. Nil before that.
    private var files: [StoredFile]?
    /// How many looks to leave out before the next try. Nil when only another list makes one worth it.
    private var looksToSkip: Int?
    /// How many to leave out after a try that finds nothing.
    private var nextPause = 0

    public init() {}

    /// The folder was looked at. True: read its files now, and then call `found`.
    public mutating func areWorthReading(_ listed: [StoredFile]) -> Bool {
        let listed = listed.sorted { $0.fileName < $1.fileName }
        if listed != files {
            files = listed
            nextPause = 0
            return true
        }
        guard let looksToSkip else { return false }
        guard looksToSkip > 0 else { return true }
        self.looksToSkip = looksToSkip - 1
        return false
    }

    /// The files were read, and none can be used. One that couldn't be opened, because it was offline or still arriving, is
    /// tried again without any change in the list, but less and less often.
    public mutating func found(_ skipped: [SkippedBackup]) {
        guard skipped.contains(where: \.mayWorkLater) else {
            looksToSkip = nil
            return
        }
        looksToSkip = nextPause
        nextPause = min(nextPause * 2 + 1, Self.longestPause)
    }
}
