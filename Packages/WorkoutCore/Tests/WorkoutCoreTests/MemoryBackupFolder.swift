import Foundation
@testable import WorkoutCore

/// A backup folder in memory, which fails, waits and damages files when a test says so.
actor MemoryBackupFolder: BackupFolder {
    enum Step: Hashable, Sendable {
        case files, write, read, remove
    }

    enum Call: Equatable, Sendable {
        case files, write(String), read(String), remove(String)
    }

    private struct Stored {
        var file: StoredFile
        var bytes: Data
    }

    private(set) var calls: [Call] = []
    private var stored: [Stored] = []
    /// What a new file's upload state is.
    private var newUpload: UploadState
    private var problems: [Step: BackupProblem] = [:]
    /// A write that fails leaves half a file behind.
    private var leavesBrokenFiles = false
    /// A write works, but what is read back later isn't what was written.
    private var damagesFiles = false
    private var held: Set<Step> = []
    private var paused: [Step: CheckedContinuation<Void, Never>] = [:]
    private var waiting: [Step: CheckedContinuation<Void, Never>] = [:]

    init(newUpload: UploadState = .waiting) {
        self.newUpload = newUpload
    }

    // MARK: Looking

    /// Oldest first.
    var names: [String] { stored.map(\.file.fileName) }
    var written: [String] { calls.compactMap { if case .write(let name) = $0 { name } else { nil } } }
    var removed: [String] { calls.compactMap { if case .remove(let name) = $0 { name } else { nil } } }

    func bytes(of fileName: String) -> Data? {
        stored.first { $0.file.fileName == fileName }?.bytes
    }

    func forgetCalls() { calls = [] }

    // MARK: Setting up

    /// Puts a file there without a call.
    func add(_ fileName: String, bytes: Data = Data(), upload: UploadState = .uploaded) {
        stored.append(Stored(file: StoredFile(fileName: fileName, upload: upload), bytes: bytes))
    }

    /// The user deletes a file in the Files app.
    func lose(_ fileName: String) { stored.removeAll { $0.file.fileName == fileName } }

    /// Sets the upload state of one file, or of all.
    func setUpload(_ state: UploadState, of fileName: String? = nil) {
        for index in stored.indices where fileName == nil || stored[index].file.fileName == fileName {
            stored[index].file.upload = state
        }
    }

    func setNewUpload(_ state: UploadState) { newUpload = state }
    func fail(_ step: Step, with problem: BackupProblem?) { problems[step] = problem }
    func leaveBrokenFiles(_ leaves: Bool) { leavesBrokenFiles = leaves }
    func damageFiles(_ damages: Bool) { damagesFiles = damages }

    /// Damages a file that is already there.
    func damage(_ fileName: String) {
        for index in stored.indices where stored[index].file.fileName == fileName {
            stored[index].bytes = Self.damaged(stored[index].bytes)
        }
    }

    // MARK: Waiting

    /// Makes the next call of this kind wait until `release`. It has done its work by then, and only its answer
    /// is late.
    func hold(_ step: Step) { held.insert(step) }

    /// Returns once the held call has arrived.
    func arrival(of step: Step) async {
        guard paused[step] == nil else { return }
        await withCheckedContinuation { waiting[step] = $0 }
    }

    func release(_ step: Step) {
        held.remove(step)
        paused.removeValue(forKey: step)?.resume()
    }

    /// Like the real folder, a call that waits ends at once when its task is cancelled.
    private func pause(_ step: Step) async {
        guard held.remove(step) != nil else { return }
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                paused[step] = continuation
                waiting.removeValue(forKey: step)?.resume()
            }
        } onCancel: {
            Task { await release(step) }
        }
    }

    /// What the real folder was seen to throw then.
    private static let cancelled = BackupProblem.other("NSCocoaErrorDomain 3072")

    // MARK: BackupFolder

    func files() async throws(BackupProblem) -> [StoredFile] {
        calls.append(.files)
        let (files, problem) = (stored.map(\.file), problems[.files])
        await pause(.files)
        if Task.isCancelled { throw Self.cancelled }
        if let problem { throw problem }
        return files
    }

    func write(_ bytes: Data, as fileName: String) async throws(BackupProblem) {
        calls.append(.write(fileName))
        let problem = names.contains(fileName) ? .other("the name is taken") : problems[.write]
        if problem == nil {
            add(fileName, bytes: damagesFiles ? Self.damaged(bytes) : bytes, upload: newUpload)
        } else if leavesBrokenFiles {
            add(fileName, bytes: bytes.prefix(bytes.count / 2), upload: newUpload)
        }
        await pause(.write)
        if let problem { throw problem }
    }

    func read(_ fileName: String) async throws(BackupProblem) -> Data {
        calls.append(.read(fileName))
        let (bytes, problem) = (bytes(of: fileName), problems[.read])
        await pause(.read)
        if Task.isCancelled { throw Self.cancelled }
        if let problem { throw problem }
        guard let bytes else { throw .other("no such file") }
        return bytes
    }

    func remove(_ fileName: String) async throws(BackupProblem) {
        calls.append(.remove(fileName))
        let problem = problems[.remove]
        if problem == nil { lose(fileName) }
        await pause(.remove)
        if let problem { throw problem }
    }

    /// The same length, with one byte of the data changed.
    private static func damaged(_ bytes: Data) -> Data {
        var bytes = bytes
        if let index = bytes.lastIndex(of: UInt8(ascii: "0")) { bytes[index] = UInt8(ascii: "1") }
        return bytes
    }
}
