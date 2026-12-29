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
        case isRequested = "backupIsRequested"
        case finishedCount = "backupFinishedCount"
        case problem = "backupProblem"
        case runProblem = "backupRunProblem"
        case failingSince = "backupFailingSince"
        case waitingSince = "backupWaitingSince"
        case replaceable = "backupReplaceable"
        case doubtful = "backupDoubtful"
        case untouchedChecksum = "backupUntouchedChecksum"
        case untouchedCounts = "backupUntouchedCounts"
        case noFolderSince = "backupNoFolderSince"
        case startIsChosen = "backupStartIsChosen"
        case restore = "backupRestore"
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
    /// the next backup is written whatever the data is. What is about the data itself stays, and so does a backup
    /// the user asked for.
    public func folderChosen(bookmark: Data, name: String) {
        self.bookmark = bookmark
        folderName = name
        forgetFilesInFolder()
    }

    private func forgetFilesInFolder() {
        last = nil
        problem = nil
        runProblem = nil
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

    /// Something was saved. Returns whether a workout was finished or imported by it. `finishedCount`: how many finished
    /// workouts there are now; nil if that couldn't be read.
    public func dataWasSaved(finishedCount count: Int?) -> Bool {
        hasChanges = true
        guard let count else { return false }
        let before = finishedCount ?? count
        finishedCount = count
        return count > before
    }

    /// Call it when the app is first opened after a launch, with how many finished workouts there are; nil if that couldn't
    /// be read. Every save tells `dataWasSaved`, so another number than noted means that a version of the app without
    /// backups was used meanwhile. Then what it saved is owed a backup.
    public func lookedAtStore(finishedCount count: Int?) {
        guard let count, let noted = finishedCount, count != noted else { return }
        hasChanges = true
        // Or the next save would look as if it had finished them.
        finishedCount = count
    }

    /// Whether to try a backup when the app opens: something isn't in one, there is a problem, or there is none yet.
    public var needsBackup: Bool {
        hasChanges || problem != nil || last == nil
    }

    /// When the backup being made was started. Still being set at launch means that the app was closed half way,
    /// after `hasChanges` was cleared.
    var runStartedAt: Date? {
        get { value(.runStartedAt) }
        set { set(newValue, .runStartedAt) }
    }

    /// Whether the user asked for a backup that isn't made yet. Then one is owed even of data that is untouched.
    /// `hasChanges` is set too for as long as no run is under way.
    var isRequested: Bool {
        get { defaults.bool(forKey: Key.isRequested.rawValue) }
        set { defaults.set(newValue, forKey: Key.isRequested.rawValue) }
    }

    /// The user wants a backup, whatever the data is: they asked for one, or chose a folder for them. Stored before
    /// one is started, so the wish survives the app being closed.
    public func requestBackup() {
        isRequested = true
        hasChanges = true
    }

    /// How many finished workouts there were when last looked at. More than that means one was finished.
    public var finishedCount: Int? {
        get { value(.finishedCount) }
        set { set(newValue, .finishedCount) }
    }

    /// The checksum of the starter data, or of what was just restored. While the data is still that, nothing of
    /// the user's can be lost by restoring, and without a backup yet, none is made unless they ask for one.
    public var untouchedChecksum: String? {
        get { value(.untouchedChecksum) }
        set { set(newValue, .untouchedChecksum) }
    }

    /// How much is in the data `untouchedChecksum` is of. Other counts in the store tell at once that it isn't untouched.
    /// Nil when that isn't known.
    var untouchedCounts: BackupCounts? {
        get { value(.untouchedCounts) }
        set { set(newValue, .untouchedCounts) }
    }

    /// Whether the user chose between restoring and starting new.
    public var startIsChosen: Bool {
        get { defaults.bool(forKey: Key.startIsChosen.rawValue) }
        set { defaults.set(newValue, forKey: Key.startIsChosen.rawValue) }
    }

    // MARK: Restoring

    /// The restore under way: written down before the store is touched, and removed as the very last step. Also nil
    /// when what is stored can't be read, so ask `restoreIsUnfinished` whether there is one.
    public var restore: RestoreRecord? {
        get { value(.restore) }
        set { set(newValue, .restore) }
    }

    /// Whether a restore was begun and not completed. Then nobody knows whether the store holds the user's data, so
    /// nothing is backed up, and the user is asked again what to do. True also for a record that can't be read.
    public var restoreIsUnfinished: Bool {
        defaults.data(forKey: Key.restore.rawValue) != nil
    }

    /// The store now holds exactly what `record` says. The file it came from is the newest backup, if its folder is
    /// the backup folder from now on. Can be done again after being cut off.
    func dataWasRestored(_ record: RestoreRecord, now: Date) {
        // From here on, a backup under way counts as cut short, and the files found in the folder are never removed.
        renewInstall()
        if let bookmark = record.bookmark, let folderName = record.folderName {
            folderChosen(bookmark: bookmark, name: folderName)
        } else {
            bookmark = nil
            folderName = nil
            forgetFilesInFolder()
            noFolderSince = now
        }
        last = record.last
        finishedCount = record.last.counts.workouts
        // The counts first, as in `RestoreSession.setupFinished`.
        untouchedCounts = record.last.counts
        untouchedChecksum = record.last.checksum
        startIsChosen = true
        isRequested = false
        runStartedAt = nil
        hasChanges = false
    }

    /// The store was emptied, to start new. The folder stays, but what is in it isn't a backup of what comes now, and
    /// what was wrong or asked for before was about data that is gone.
    func dataWasCleared() {
        renewInstall()
        forgetFilesInFolder()
        isRequested = false
        finishedCount = 0
        runStartedAt = nil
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

    /// What went wrong with making a backup since the last one that worked, and only one that works ends it. While
    /// the folder can't be reached, `problem` says that instead, and this again afterwards. Nil when all that is
    /// wrong was seen by looking at the folder; then looking again can end it too.
    var runProblem: BackupProblem? {
        get { value(.runProblem) }
        set { set(newValue, .runProblem) }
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
