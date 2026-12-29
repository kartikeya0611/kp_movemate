import Foundation

/// Whether a file in the backup folder has reached iCloud.
public enum UploadState: Codable, Equatable, Sendable {
    case uploaded, waiting, iCloudFull, unknown
}

/// A file in the backup folder.
public struct StoredFile: Equatable, Sendable {
    public var fileName: String
    public var upload: UploadState

    public init(fileName: String, upload: UploadState) {
        self.fileName = fileName
        self.upload = upload
    }
}

/// Why the backup folder couldn't do what was asked.
public enum BackupProblem: Error, Codable, Equatable, Sendable {
    case folderMissing, accessWithdrawn, notInICloudDrive, iCloudOff, iCloudFull, phoneFull, offline, proofFailed
    /// Anything else. The text holds only an error's domain and code, never a path, a file name or content,
    /// because it is kept and may be logged.
    case other(String)
}

/// The folder the backups are kept in. A protocol, so that tests and previews never touch a real one.
public protocol BackupFolder: Sendable {
    /// All .json files. `StoredFile.fileName` is the real name, also of a file not yet on the phone.
    func files() async throws(BackupProblem) -> [StoredFile]
    /// Never replaces a file. Reads it back and compares.
    func write(_ bytes: Data, as fileName: String) async throws(BackupProblem)
    /// Downloads first if needed.
    func read(_ fileName: String) async throws(BackupProblem) -> Data
    func remove(_ fileName: String) async throws(BackupProblem)
}
