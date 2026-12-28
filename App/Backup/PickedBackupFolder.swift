import FileProvider
import Foundation
import OSLog
import WorkoutCore

/// The folder the user picked for backups, in iCloud Drive. The app keeps only a bookmark, which finds the folder
/// again after it was moved or renamed.
///
/// Every call opens the folder afresh and closes it again. File work can wait for a download or for iCloud, so it
/// runs on a queue of its own. Cancelling the calling task ends the waiting.
struct PickedBackupFolder: BackupFolder {
    /// Several calls can wait side by side: a download doesn't hold up a new backup.
    private static let queue = DispatchQueue(
        label: "io.github.kartikeya0611.workout.backup-folder", qos: .userInitiated, attributes: .concurrent)
    /// Never a path or a file name.
    private static let logger = Logger(subsystem: "io.github.kartikeya0611.workout", category: "backup")

    private let bookmark: Data
    private let onNewBookmark: @Sendable (Data) -> Void

    /// `onNewBookmark` gets the bookmark to keep from now on, when iOS says the old one is out of date. It is not
    /// called on the main actor.
    init(bookmark: Data, onNewBookmark: @escaping @Sendable (Data) -> Void) {
        self.bookmark = bookmark
        self.onNewBookmark = onNewBookmark
    }

    /// Reads what a folder from the picker is, and makes its bookmark. Call it off the main actor: it asks iCloud.
    static func describe(
        _ url: URL
    ) throws(BackupProblem) -> (bookmark: Data, name: String, isInICloudDrive: Bool) {
        do {
            return try opened(url) {
                let name = try url.resourceValues(forKeys: [.localizedNameKey]).localizedName
                return (try url.bookmarkData(), name ?? url.lastPathComponent, try isInICloudDrive(url))
            }
        } catch {
            throw problem(error, at: "describing", whenNotFound: .folderMissing)
        }
    }

    // MARK: BackupFolder

    func files() async throws(BackupProblem) -> [StoredFile] {
        try await inFolder("listing", whenNotFound: .folderMissing) { folder, coordinator in
            // Without that option, iOS could first download what is in the folder.
            try coordinator.read(folder, options: .immediatelyAvailableMetadataOnly) { url in
                Self.storedFiles(try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil))
            }
        }
    }

    func write(_ bytes: Data, as fileName: String) async throws(BackupProblem) {
        try await inFolder("writing", whenNotFound: .folderMissing) { folder, coordinator in
            // Moved out of iCloud Drive since it was picked: a backup there would be lost with the phone.
            guard try Self.isInICloudDrive(folder) else { throw BackupProblem.notInICloudDrive }
            // `.forReplacing` is Apple's option for creating a file. Nothing is replaced: see `writeNew`.
            try coordinator.write(Self.file(fileName, in: folder), options: .forReplacing) { url in
                try Self.writeNew(bytes, to: url)
            }
        }
    }

    func read(_ fileName: String) async throws(BackupProblem) -> Data {
        try await inFolder("reading") { folder, coordinator in
            // A coordinated read downloads the file first.
            try coordinator.read(Self.file(fileName, in: folder), options: []) { try Data(contentsOf: $0) }
        }
    }

    func remove(_ fileName: String) async throws(BackupProblem) {
        try await inFolder("removing") { folder, coordinator in
            let file = try Self.file(fileName, in: folder)
            try coordinator.write(file, options: .forDeleting) { url in
                // If the file was renamed or moved while waiting, iOS passes on where it is now. Then it is no
                // longer the one to remove.
                guard url.resolvingSymlinksInPath() == file.resolvingSymlinksInPath() else {
                    throw CocoaError(.fileNoSuchFile)
                }
                let entry = Self.entry(for: url) ?? url
                guard try entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory != true else {
                    throw CocoaError(.fileWriteInvalidFileName)
                }
                try FileManager.default.removeItem(at: entry)
            }
        }
    }

    // MARK: Opening the folder

    /// Does `work` on the queue, with the folder open. `whenNotFound` is the problem if something isn't there; nil
    /// if that may be a file only.
    private func inFolder<Value: Sendable>(
        _ step: String, whenNotFound: BackupProblem? = nil,
        _ work: @escaping @Sendable (URL, NSFileCoordinator) throws -> Value
    ) async throws(BackupProblem) -> Value {
        // Used by one thread only, except for `cancel()`, which Apple allows from any thread. Cancelled before it
        // starts, it doesn't start at all.
        nonisolated(unsafe) let coordinator = NSFileCoordinator()
        let result: Result<Value, BackupProblem> = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                Self.queue.async {
                    continuation.resume(returning: Result { () throws(BackupProblem) in
                        do {
                            return try opened { try work($0, coordinator) }
                        } catch {
                            throw Self.problem(error, at: step, whenNotFound: whenNotFound)
                        }
                    })
                }
            }
        } onCancel: {
            coordinator.cancel()
        }
        return try result.get()
    }

    private func opened<Value>(_ work: (URL) throws -> Value) throws -> Value {
        var isStale = false
        let folder: URL
        do {
            // Otherwise finding the folder would also open it, without anything closing it again.
            folder = try URL(
                resolvingBookmarkData: bookmark, options: .withoutImplicitStartAccessing,
                bookmarkDataIsStale: &isStale)
        } catch {
            throw Self.problem(error, at: "finding the folder", whenNotFound: .folderMissing)
        }
        return try Self.opened(folder) {
            if isStale {
                do {
                    onNewBookmark(try folder.bookmarkData())
                } catch {
                    // The old one still worked, and the next call tries again.
                    Self.logger.error("No new bookmark: \(Self.codes(error), privacy: .public)")
                }
            }
            return try work(folder)
        }
    }

    /// Does `work` with access to the folder, if it is there and not in Recently Deleted.
    private static func opened<Value>(_ folder: URL, _ work: () throws -> Value) throws -> Value {
        let hasAccess = folder.startAccessingSecurityScopedResource()
        defer {
            if hasAccess { folder.stopAccessingSecurityScopedResource() }
        }
        let signs = trashSigns(folder)
        guard signs.isEmpty else {
            logger.error("The folder is in Recently Deleted, says: \(signs.joined(separator: ", "), privacy: .public)")
            throw BackupProblem.folderMissing
        }
        guard hasAccess else { throw BackupProblem.accessWithdrawn }
        do {
            _ = try folder.checkResourceIsReachable()
        } catch {
            throw problem(error, at: "reaching the folder", whenNotFound: .folderMissing)
        }
        return try work()
    }

    /// For a folder that is only on the phone iOS may say no, or nothing at all.
    private static func isInICloudDrive(_ folder: URL) throws -> Bool {
        try folder.resourceValues(forKeys: [.isUbiquitousItemKey]).isUbiquitousItem == true
    }

    /// What says that the folder is in Recently Deleted. One sign is enough: a backup there would be gone after 30
    /// days, while a wrong alarm only asks the user to choose a folder.
    static func trashSigns(_ folder: URL) -> [String] {
        var signs: [String] = []
        var relationship = FileManager.URLRelationship.other
        // With no domain given, it uses the trash that belongs to the folder's place.
        if (try? FileManager.default.getRelationship(
            &relationship, of: .trashDirectory, in: [], toItemAt: folder)) != nil, relationship != .other {
            signs.append("system")
        }
        if folder.pathComponents.contains(".Trash") { signs.append("path") }
        return signs
    }

    // MARK: Files

    /// A file directly in the folder. Any name that could lead elsewhere, or to a hidden file, is refused.
    private static func file(_ fileName: String, in folder: URL) throws -> URL {
        guard !fileName.isEmpty, !fileName.hasPrefix("."), !fileName.contains("/"), !fileName.contains("..") else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        return folder.appending(component: fileName, directoryHint: .notDirectory)
    }

    /// iOS can keep a small stand-in for a file that isn't on the phone: ".Name.json.icloud" for "Name.json".
    /// (Or an entry with the real name and no content, which needs no special care.)
    private static func realName(_ entry: URL) -> String {
        let name = entry.lastPathComponent
        guard name.hasPrefix("."), name.hasSuffix(".icloud") else { return name }
        return String(name.dropFirst().dropLast(".icloud".count))
    }

    /// What is there under a file's real name: the file, or else its stand-in. Nil if neither.
    private static func entry(for file: URL) -> URL? {
        let standIn = file.deletingLastPathComponent()
            .appending(component: ".\(file.lastPathComponent).icloud", directoryHint: .notDirectory)
        return [file, standIn].first { (try? $0.checkResourceIsReachable()) == true }
    }

    private static func storedFiles(_ entries: [URL]) -> [StoredFile] {
        var uploads: [String: UploadState] = [:]
        // The files themselves first, so that a stand-in left beside its file doesn't count.
        for entry in entries.sorted(by: { !$0.lastPathComponent.hasPrefix(".") && $1.lastPathComponent.hasPrefix(".") }) {
            let name = realName(entry)
            guard !name.hasPrefix("."), name.lowercased().hasSuffix(".json"), uploads[name] == nil else { continue }
            let values = try? entry.resourceValues(forKeys: [
                .isDirectoryKey, .ubiquitousItemIsUploadedKey, .ubiquitousItemUploadingErrorKey,
            ])
            guard values?.isDirectory != true else { continue }
            uploads[name] = uploadState(values)
        }
        return uploads.map { StoredFile(fileName: $0.key, upload: $0.value) }.sorted { $0.fileName < $1.fileName }
    }

    private static func uploadState(_ values: URLResourceValues?) -> UploadState {
        guard let isUploaded = values?.ubiquitousItemIsUploaded else { return .unknown }
        if isUploaded { return .uploaded }
        guard let error = values?.ubiquitousItemUploadingError else { return .waiting }
        switch problem(error, at: "uploading") {
        case .iCloudFull: return .iCloudFull
        case .offline: return .waiting
        default: return .unknown
        }
    }

    /// Writes a file that isn't there yet, and reads it back. If that fails, it takes away what it wrote.
    private static func writeNew(_ bytes: Data, to url: URL) throws {
        guard entry(for: url) == nil else { throw CocoaError(.fileWriteFileExists) }
        do {
            try bytes.write(to: url, options: .withoutOverwriting)
            guard try Data(contentsOf: url) == bytes else { throw BackupProblem.proofFailed }
        } catch let error as CocoaError where error.code == .fileWriteFileExists {
            // Someone else's, made in the last moment.
            throw error
        } catch {
            if entry(for: url) != nil {
                do {
                    try FileManager.default.removeItem(at: url)
                } catch {
                    logger.error("A half-written file is left: \(codes(error), privacy: .public)")
                }
            }
            throw error
        }
    }

    // MARK: Problems

    /// Tells the problems apart by their codes, and logs the codes.
    private static func problem(
        _ error: any Error, at step: String, whenNotFound: BackupProblem? = nil
    ) -> BackupProblem {
        // Already told apart, and logged if it had a code.
        if let problem = error as? BackupProblem { return problem }
        logger.error("Folder, \(step, privacy: .public): \(codes(error), privacy: .public)")
        for error in chain(error) {
            switch (error.domain, error.code) {
            case (NSFileProviderErrorDomain, NSFileProviderError.insufficientQuota.rawValue),
                 (NSCocoaErrorDomain, CocoaError.ubiquitousFileNotUploadedDueToQuota.rawValue):
                return .iCloudFull
            case (NSFileProviderErrorDomain, NSFileProviderError.serverUnreachable.rawValue),
                 (NSCocoaErrorDomain, CocoaError.ubiquitousFileUbiquityServerNotAvailable.rawValue):
                return .offline
            case (NSCocoaErrorDomain, CocoaError.fileWriteOutOfSpace.rawValue):
                return .phoneFull
            case (NSCocoaErrorDomain, CocoaError.fileNoSuchFile.rawValue),
                 (NSCocoaErrorDomain, CocoaError.fileReadNoSuchFile.rawValue),
                 (NSFileProviderErrorDomain, NSFileProviderError.noSuchItem.rawValue):
                if let whenNotFound { return whenNotFound }
            default:
                break
            }
        }
        let error = error as NSError
        return .other("\(error.domain) \(error.code)")
    }

    /// The error and the ones it says caused it: iOS often wraps the telling one.
    private static func chain(_ error: any Error) -> [NSError] {
        let error = error as NSError
        return [error] + error.underlyingErrors.flatMap(chain)
    }

    /// Domains and codes only. The rest of an error can hold a path.
    private static func codes(_ error: any Error) -> String {
        chain(error).map { "\($0.domain) \($0.code)" }.joined(separator: " < ")
    }
}

extension NSFileCoordinator {
    fileprivate func read<Value>(
        _ url: URL, options: ReadingOptions, _ work: (URL) throws -> Value
    ) throws -> Value {
        var refusal: NSError?
        var result: Result<Value, any Error>?
        coordinate(readingItemAt: url, options: options, error: &refusal) { url in
            result = Result { try work(url) }
        }
        return try Self.outcome(result, refusal)
    }

    fileprivate func write(_ url: URL, options: WritingOptions, _ work: (URL) throws -> Void) throws {
        var refusal: NSError?
        var result: Result<Void, any Error>?
        coordinate(writingItemAt: url, options: options, error: &refusal) { url in
            result = Result { try work(url) }
        }
        try Self.outcome(result, refusal)
    }

    /// `work` hasn't run if the coordinator refused or was cancelled.
    private static func outcome<Value>(_ result: Result<Value, any Error>?, _ refusal: NSError?) throws -> Value {
        guard let result else { throw refusal ?? CocoaError(.userCancelled) }
        return try result.get()
    }
}
