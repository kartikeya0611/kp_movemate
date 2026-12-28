import Foundation

/// The newest backup that worked.
public struct LastBackup: Codable, Equatable, Sendable {
    public var fileName: String
    public var date: Date
    /// Of the data in it. Empty once a proof has failed: then no data counts as already backed up, and the next
    /// backup is proved again.
    public var checksum: String
    public var counts: BackupCounts
    public var kind: BackupKind
    /// As the folder last told it.
    public var upload: UploadState

    public init(
        fileName: String, date: Date, checksum: String, counts: BackupCounts, kind: BackupKind, upload: UploadState
    ) {
        self.fileName = fileName
        self.date = date
        self.checksum = checksum
        self.counts = counts
        self.kind = kind
        self.upload = upload
    }
}

/// What the app remembers about backups, kept in `UserDefaults` like `MuseMemory`. Nothing is cached, so every
/// instance with the same defaults agrees. A stored value that can't be read any more counts as absent.
@MainActor
public final class BackupMemory {
    enum Key: String, CaseIterable {
        case bookmark = "backupBookmark"
        case folderName = "backupFolderName"
        case install = "backupInstall"
        case last = "backupLast"
        case hasChanges = "backupHasChanges"
        case runStartedAt = "backupRunStartedAt"
        case finishedCount = "backupFinishedCount"
        case problem = "backupProblem"
        case problemNeedsBackup = "backupProblemNeedsBackup"
        case failingSince = "backupFailingSince"
        case waitingSince = "backupWaitingSince"
        case replaceable = "backupReplaceable"
        case doubtful = "backupDoubtful"
        case untouchedChecksum = "backupUntouchedChecksum"
        case noFolderSince = "backupNoFolderSince"
        case startIsChosen = "backupStartIsChosen"
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    // MARK: The folder

    /// How iOS finds the chosen folder again.
    public var bookmark: Data? {
        get { value(.bookmark) }
        set { set(newValue, .bookmark) }
    }

    public var folderName: String? {
        get { value(.folderName) }
        set { set(newValue, .folderName) }
    }

    /// Another folder, or the same one chosen again. What was known about the backups in the old one goes, so
    /// the next backup is written whatever the data is. What is about the data itself stays.
    public func folderChosen(bookmark: Data, name: String) {
        self.bookmark = bookmark
        folderName = name
        last = nil
        problem = nil
        problemNeedsBackup = false
        failingSince = nil
        waitingSince = nil
        noFolderSince = nil
        replaceable = []
    }

    /// The mark in the names of the files this installation writes, made on first use. Only files with it are
    /// ever removed.
    public var install: String {
        if let install: String = value(.install) { return install }
        renewInstall()
        return value(.install) ?? ""
    }

    /// Gives a new mark, so that the files written until now are never removed by the app.
    public func renewInstall() {
        set(String(UUID().uuidString.prefix(8)).lowercased(), .install)
    }

    // MARK: The data

    /// Whether something was saved that isn't in a backup yet. The app sets it after every save, and
    /// `BackupRunner` clears it.
    public var hasChanges: Bool {
        get { defaults.bool(forKey: Key.hasChanges.rawValue) }
        set { defaults.set(newValue, forKey: Key.hasChanges.rawValue) }
    }

    /// When the backup being made was started. Still being set at launch means that the app was closed half way,
    /// after `hasChanges` was cleared.
    var runStartedAt: Date? {
        get { value(.runStartedAt) }
        set { set(newValue, .runStartedAt) }
    }

    /// How many finished workouts there were when last looked at. More than that means one was finished.
    public var finishedCount: Int? {
        get { value(.finishedCount) }
        set { set(newValue, .finishedCount) }
    }

    /// The checksum of the starter data, or of what was just restored. While the data is still that, there is
    /// nothing of the user's to back up.
    public var untouchedChecksum: String? {
        get { value(.untouchedChecksum) }
        set { set(newValue, .untouchedChecksum) }
    }

    /// Whether the user chose between restoring and starting new.
    public var startIsChosen: Bool {
        get { defaults.bool(forKey: Key.startIsChosen.rawValue) }
        set { defaults.set(newValue, forKey: Key.startIsChosen.rawValue) }
    }

    // MARK: How backups stand

    public var last: LastBackup? {
        get { value(.last) }
        set { set(newValue, .last) }
    }

    /// Why backups don't work, until they do.
    public var problem: BackupProblem? {
        get { value(.problem) }
        set { set(newValue, .problem) }
    }

    /// Whether only a backup that works ends `problem`, because making one has failed since the last that did.
    /// False when all that is wrong was seen by looking at the folder; then looking again can end it too.
    var problemNeedsBackup: Bool {
        get { defaults.bool(forKey: Key.problemNeedsBackup.rawValue) }
        set { defaults.set(newValue, forKey: Key.problemNeedsBackup.rawValue) }
    }

    /// When the first problem since the last good backup came up.
    public var failingSince: Date? {
        get { value(.failingSince) }
        set { set(newValue, .failingSince) }
    }

    /// Since when the newest backup isn't in iCloud: when the first one was made since one was last seen there, or
    /// when it was seen not to be there any more. Nil while it is.
    public var waitingSince: Date? {
        get { value(.waitingSince) }
        set { set(newValue, .waitingSince) }
    }

    /// Set when the data was restored from a folder outside iCloud Drive and no backup folder was chosen yet.
    public var noFolderSince: Date? {
        get { value(.noFolderSince) }
        set { set(newValue, .noFolderSince) }
    }

    // MARK: Files

    /// Names of backups that a later one of the same day takes the place of, once that is in iCloud.
    public var replaceable: Set<String> {
        get { value(.replaceable) ?? [] }
        set { set(newValue, .replaceable) }
    }

    /// Names of files that may be broken: being written now, cut off, or found not to match the data. They never
    /// count as backups when old ones are removed, and stay in the folder. Names carry this installation's mark
    /// and the time, so choosing another folder needn't clear it.
    var doubtful: Set<String> {
        get { value(.doubtful) ?? [] }
        set { set(newValue, .doubtful) }
    }

    // MARK: Storing

    private func value<Value: Decodable>(_ key: Key) -> Value? {
        guard let data = defaults.data(forKey: key.rawValue) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    private func set<Value: Encodable>(_ value: Value?, _ key: Key) {
        if let value, let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key.rawValue)
        } else {
            defaults.removeObject(forKey: key.rawValue)
        }
    }
}
