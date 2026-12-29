import Foundation

/// What is known about the backups in the folder the user restores from. The preview on screen never changes by
/// itself, so this tells whether a newer one has arrived since, and which older ones there are.
public struct RestoreChoices: Sendable {
    /// The newest backup that can be used.
    public private(set) var newest: RestoreCandidate?
    /// Newest first.
    private var backups: [BackupName] = []
    /// The files that were there when `newest` was found. Newer ones among them can't be used.
    private var known: Set<String> = []

    public init() {}

    /// The folder was looked at.
    public mutating func listed(_ files: [StoredFile]) {
        backups = RestoreFinder.backups(in: files)
    }

    /// `RestoreFinder` chose `candidate` from the files listed last, as the newest that can be used.
    public mutating func foundNewest(_ candidate: RestoreCandidate) {
        newest = candidate
        known = Set(backups.map(\.fileName)).union([candidate.fileName])
    }

    /// Whether a backup newer than `newest` has arrived since that was found. It may still be damaged.
    public var hasNewer: Bool {
        guard let newest else { return false }
        return backups.contains { !known.contains($0.fileName) && $0.date > newest.header.createdAt }
    }

    /// `newest` and all older ones, from their names alone. Empty when there is no other to choose.
    public var list: [BackupName] {
        let list = backups.drop { $0.fileName != newest?.fileName }
        return list.count > 1 ? Array(list) : []
    }
}
