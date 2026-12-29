import Foundation

/// A backup that can't be used, and why.
public struct SkippedBackup: Equatable, Sendable {
    /// Nil when neither its name nor its content tells.
    public let date: Date?
    /// A plain sentence.
    public let message: String
    /// Whether the file couldn't be opened or checked, so that nothing is known about what is in it. It may be on its way
    /// from iCloud.
    let mayWorkLater: Bool

    init(date: Date?, message: String, mayWorkLater: Bool = false) {
        self.date = date
        self.message = message
        self.mayWorkLater = mayWorkLater
    }
}

/// A backup that was read, checked and proved, ready to be shown and restored.
public struct RestoreCandidate: Sendable {
    public struct LastWorkout: Equatable, Sendable {
        public let title: String
        public let date: Date
    }

    public let fileName: String
    public let header: BackupHeader
    let data: BackupData
    /// Of `data`, as this version writes it. Not taken from the header: a file whose bytes were laid out differently has
    /// another one there, and then the store could never be recognised as holding this backup.
    let checksum: String
    /// Newer ones that can't be used, newest first. When the candidate is a renamed file, it is every damaged one,
    /// whatever its age, because a damaged file doesn't tell when it was made.
    public let skipped: [SkippedBackup]
    /// The date of an older one with more workouts in it: the one with the most.
    public let fullerDate: Date?

    /// The workout started last.
    public var lastWorkout: LastWorkout? {
        data.workouts.max { $0.startedAt < $1.startedAt }.map { LastWorkout(title: $0.title, date: $0.startedAt) }
    }
}

/// Finds the backup to restore in a folder. It only reads.
public enum RestoreFinder {
    /// A file that was read. The data is only there if it can be used.
    private enum Reading {
        case good(BackupHeader, BackupData, checksum: String)
        case bad(message: String, mayWorkLater: Bool = false)
        /// Something else's file.
        case foreign(message: String)
    }

    /// The backups under the names the app gives them, newest first, for choosing an older one.
    public static func backups(in files: [StoredFile]) -> [BackupName] {
        files.compactMap { BackupName(fileName: $0.fileName) }
            // The file name settles the order of two made in the same second.
            .sorted { ($0.date, $0.fileName) > ($1.date, $1.fileName) }
    }

    /// The newest backup that can be used, or the one called `fileName`. Without a candidate none can be, and `skipped`
    /// says why; it is empty when there is no backup at all. A backup that can be used was read and checked, and proved by
    /// restoring it into a temporary store.
    ///
    /// Files are downloaded one at a time, and no more of them than needed. Files with other names, such as renamed
    /// backups, only count when no other can be used. Then each must be read, because only its content has the date.
    ///
    /// Thrown is what isn't one file's fault: no internet, or a folder that can't be used. When the task is cancelled
    /// it throws `.cancelled`, as soon as the folder lets go of the call it is waiting for.
    @concurrent
    public static func find(
        _ fileName: String? = nil, in folder: any BackupFolder
    ) async throws(BackupProblem) -> (candidate: RestoreCandidate?, skipped: [SkippedBackup]) {
        let files: [StoredFile]
        do { files = try await folder.files() } catch { throw Task.isCancelled ? .cancelled : error }
        let backups = backups(in: files)

        var skipped: [SkippedBackup] = []
        let named = fileName.map { [($0, BackupName(fileName: $0)?.date)] } ?? backups.map { ($0.fileName, $0.date) }
        if let candidate = try await firstUsable(of: named, among: backups, skipped: &skipped, in: folder) {
            return (candidate, skipped)
        }
        guard fileName == nil else { return (nil, skipped) }

        var others: [(fileName: String, date: Date?)] = []
        var foreign: [SkippedBackup] = []
        for file in files
        where file.fileName.lowercased().hasSuffix(".json") && BackupName(fileName: file.fileName) == nil {
            // Only the date is kept, so that a folder full of backups isn't in memory all at once.
            switch try await read(file.fileName, in: folder) {
            case .good(let header, _, _): others.append((file.fileName, header.createdAt))
            case .bad(let message, let mayWorkLater):
                skipped.append(SkippedBackup(date: nil, message: message, mayWorkLater: mayWorkLater))
            case .foreign(let message): foreign.append(SkippedBackup(date: nil, message: message))
            }
        }
        others.sort { ($0.date ?? .distantPast, $0.fileName) > ($1.date ?? .distantPast, $1.fileName) }
        // Those with proper names were all tried, so none of them is worth naming as fuller.
        let candidate = try await firstUsable(of: others, among: [], skipped: &skipped, in: folder)
        // Files of other apps are only worth a word when there is nothing else to say.
        return (candidate, candidate == nil && skipped.isEmpty ? foreign : skipped)
    }

    /// Reads and proves `files` one after the other until one can be used. The others are added to `skipped`.
    private static func firstUsable(
        of files: [(fileName: String, date: Date?)], among backups: [BackupName], skipped: inout [SkippedBackup],
        in folder: any BackupFolder
    ) async throws(BackupProblem) -> RestoreCandidate? {
        for (fileName, date) in files {
            switch try await read(fileName, in: folder, proving: true) {
            case .good(let header, let data, let checksum):
                return RestoreCandidate(
                    fileName: fileName, header: header, data: data, checksum: checksum, skipped: skipped,
                    fullerDate: fullerDate(in: backups, before: date, than: data.workouts.count))
            case .bad(let message, let mayWorkLater):
                skipped.append(SkippedBackup(date: date, message: message, mayWorkLater: mayWorkLater))
            case .foreign(let message):
                skipped.append(SkippedBackup(date: date, message: message))
            }
        }
        return nil
    }

    /// Of the older ones with more workouts, the one with the most, and of those the newest.
    private static func fullerDate(in backups: [BackupName], before date: Date?, than workouts: Int) -> Date? {
        guard let date else { return nil }
        return backups.filter { $0.date < date && $0.workouts > workouts }
            .max { ($0.workouts, $0.date) < ($1.workouts, $1.date) }?.date
    }

    private static func read(
        _ fileName: String, in folder: any BackupFolder, proving: Bool = false
    ) async throws(BackupProblem) -> Reading {
        func cannotBeRead(mayWorkLater: Bool = false) -> Reading {
            .bad(message: "This backup can't be read.", mayWorkLater: mayWorkLater)
        }
        guard !Task.isCancelled else { throw .cancelled }
        let bytes: Data
        do {
            bytes = try await folder.read(fileName)
        } catch {
            // First of all: a cancelled call ends with an error too, and that says nothing about the file.
            if Task.isCancelled { throw .cancelled }
            switch error {
            case .offline, .folderMissing, .accessWithdrawn: throw error
            default: return cannotBeRead(mayWorkLater: true)
            }
        }
        guard !Task.isCancelled else { throw .cancelled }

        let file: (header: BackupHeader, data: BackupData)
        do {
            file = try BackupFile.read(bytes)
        } catch {
            return error == .notABackup ? .foreign(message: error.message) : .bad(message: error.message)
        }
        guard let checksum = try? BackupFile.checksum(of: file.data) else { return cannotBeRead() }
        if proving {
            // Nil when the proof itself didn't work, which says nothing about the file.
            let isProved = try? await BackupRestorer.proves(file.data)
            guard !Task.isCancelled else { throw .cancelled }
            guard isProved == true else { return cannotBeRead(mayWorkLater: isProved == nil) }
        }
        return .good(file.header, file.data, checksum: checksum)
    }
}

extension BackupProblem {
    /// What `RestoreFinder.find` throws when its task was cancelled. There is nothing to tell the user then.
    public static let cancelled = BackupProblem.other("Swift.CancellationError 1")
}
