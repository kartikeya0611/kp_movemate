import Foundation
import OSLog
import SwiftData

/// Makes backups, looks at how they stand in the folder, and removes old ones. When to do so is
/// `BackupSchedule`'s, which also sees to it that only one `run` is under way.
///
/// `refresh` and `removeOldFiles` can overlap a `run`, and the user can choose another folder at any moment. So
/// each call holds on to what it started with, and what it finds out is only remembered while that still counts.
@MainActor
public final class BackupRunner {
    public enum Outcome: Equatable, Sendable {
        case written, upToDate, failed
    }

    /// Where a backup failed.
    private enum Step: String {
        case reading, listing, writing, proving
    }

    private struct Failure: Error {
        let step: Step
        let problem: BackupProblem
    }

    private struct FolderChanged: Error {}

    /// What a call started with.
    private struct Start {
        let folder: any BackupFolder
        let folderNumber: Int
        let install: String
        let last: LastBackup?
    }

    private nonisolated static let logger = Logger(
        subsystem: "io.github.kartikeya0611.workout", category: "backup")

    private let container: ModelContainer
    private let memory: BackupMemory
    private let appVersion: String
    /// Says which backups are of the same day.
    private let calendar: Calendar
    private var folderNumber = 0
    /// Raised by every end of a `run`, so that a `refresh` that looked before it doesn't overrule it.
    private var runsEnded = 0

    /// Where backups go. Nil until the user has chosen a folder. Setting it cuts short what is under way.
    public var folder: (any BackupFolder)? {
        didSet { folderNumber += 1 }
    }

    /// Make it at launch, before asking `memory` whether a backup is owed: if the app was closed during one, this
    /// marks it as owed again.
    public init(container: ModelContainer, memory: BackupMemory, appVersion: String, calendar: Calendar = .current) {
        self.container = container
        self.memory = memory
        self.appVersion = appVersion
        self.calendar = calendar
        if memory.runIsUnfinished {
            memory.hasChanges = true
            memory.runIsUnfinished = false
        }
    }

    private func start() -> Start? {
        guard let folder else { return nil }
        return Start(folder: folder, folderNumber: folderNumber, install: memory.install, last: memory.last)
    }

    /// Whether the folder, and the installation's mark, are still the ones the call started with.
    private func isCurrent(_ start: Start) -> Bool {
        folderNumber == start.folderNumber && memory.install == start.install
    }

    // MARK: Making a backup

    /// Backs up the data unless that is already done. It never throws: what went wrong is in `memory.problem`.
    public func run(_ kind: BackupKind, now: Date) async -> Outcome {
        guard let start = start() else {
            memory.hasChanges = true
            return .failed
        }
        // Cleared before reading, so that a save from here on marks the data as changed again.
        memory.runIsUnfinished = true
        memory.hasChanges = false
        do {
            let outcome = try await backUp(kind, from: start, now: now)
            Self.logger.info("\(kind.rawValue, privacy: .public) backup: \(String(describing: outcome), privacy: .public)")
            return outcome
        } catch {
            memory.hasChanges = true
            memory.runIsUnfinished = false
            if let failure = error as? Failure, isCurrent(start) {
                failed(failure, now: now)
            } else {
                Self.logger.info("Backup cut short: the folder changed")
            }
            return .failed
        }
    }

    private func backUp(_ kind: BackupKind, from start: Start, now: Date) async throws -> Outcome {
        let (data, backup) = try await during(.reading, start) {
            try await Self.read(container, createdAt: now, appVersion: appVersion, install: start.install)
        }
        // After a save during the reading the app has counted more recently.
        if !memory.hasChanges { memory.finishedCount = data.workouts.count }
        let checksum = backup.header.checksum
        if kind != .manual, checksum == memory.untouchedChecksum {
            ended()
            return .upToDate
        }

        let files = try await during(.listing, start) { try await start.folder.files() }
        if let last = start.last, last.checksum == checksum,
           let file = files.first(where: { $0.fileName == last.fileName }) {
            if kind == .manual { try await prove(last.fileName, holds: data, checksum: checksum, start) }
            isUpToDate(file.upload, now: now)
            return .upToDate
        }

        let name = Self.freeName(
            for: kind, workouts: data.workouts.count, install: start.install, now: now, in: files)
        // Until it is known to be good.
        memory.doubtful.insert(name)
        try await during(.writing, start) { try await start.folder.write(backup.bytes, as: name) }
        // The first in a folder, and the first after a proof that failed, are proved too.
        if kind == .manual || start.last?.checksum.isEmpty != false {
            try await prove(name, holds: data, checksum: checksum, start)
        }
        let new = LastBackup(
            fileName: name, date: now, checksum: checksum, counts: backup.header.counts, kind: kind,
            upload: .unknown)
        try await written(new, start, now: now)
        return .written
    }

    /// Reading and encoding as one step off the main actor. The reader goes to it for each slice.
    @concurrent
    private nonisolated static func read(
        _ container: ModelContainer, createdAt: Date, appVersion: String, install: String
    ) async throws -> (BackupData, EncodedBackup) {
        let data = try await BackupReader(modelContainer: container).read()
        return (data, try BackupFile.encode(data, createdAt: createdAt, appVersion: appVersion, install: install))
    }

    /// One second later for as long as the name is taken.
    private static func freeName(
        for kind: BackupKind, workouts: Int, install: String, now: Date, in files: [StoredFile]
    ) -> String {
        let taken = Set(files.map(\.fileName))
        var name = BackupName(date: now, workouts: workouts, kind: kind, install: install)
        while taken.contains(name.fileName) { name.date += 1 }
        return name.fileName
    }

    /// Reads the file back from the folder and restores it into a temporary store.
    private func prove(_ fileName: String, holds data: BackupData, checksum: String, _ start: Start) async throws {
        let bytes = try await during(.proving, start) { try await start.folder.read(fileName) }
        let isGood = try await during(.proving, start) { await Self.isGood(bytes, holds: data, checksum: checksum) }
        guard isGood else {
            memory.doubtful.insert(fileName)
            memory.last?.checksum = ""
            throw Failure(step: .proving, problem: .proofFailed)
        }
        Self.logger.info("Proof ok")
    }

    @concurrent
    private nonisolated static func isGood(_ bytes: Data, holds data: BackupData, checksum: String) async -> Bool {
        do {
            let file = try BackupFile.read(bytes)
            guard file.header.checksum == checksum, file.data == data else { return false }
            return try await BackupRestorer.proves(file.data)
        } catch {
            logger.error("Proof failed: \(code(of: error), privacy: .public)")
            return false
        }
    }

    /// Runs one step. It fails when the step does, and also when the folder was changed meanwhile.
    private func during<Value>(
        _ step: Step, _ start: Start, _ work: () async throws -> Value
    ) async throws -> Value {
        let value: Value
        do {
            value = try await work()
        } catch {
            throw Failure(step: step, problem: error as? BackupProblem ?? .other(Self.code(of: error)))
        }
        guard isCurrent(start) else { throw FolderChanged() }
        return value
    }

    private nonisolated static func code(of error: any Error) -> String {
        let error = error as NSError
        return "\(error.domain) \(error.code)"
    }

    // MARK: Ends

    private func written(_ new: LastBackup, _ start: Start, now: Date) async throws {
        memory.last = new
        memory.doubtful.remove(new.fileName)
        if let previous = start.last, takesThePlace(new, of: previous) {
            memory.replaceable.insert(previous.fileName)
        }
        let fullSince = memory.problem == .iCloudFull ? memory.failingSince : nil
        clearProblem()
        if memory.waitingSince == nil { memory.waitingSince = now }
        ended()

        // The new file may not be listed yet, and then nothing is known about it.
        let files = try? await start.folder.files()
        guard isCurrent(start) else { throw FolderChanged() }
        guard let files else { return }
        if let file = files.first(where: { $0.fileName == new.fileName }) {
            sawUpload(file.upload, now: fullSince ?? now)
        }
        await removeOld(files, last: new.fileName, start)
    }

    private func isUpToDate(_ upload: UploadState, now: Date) {
        // Being up to date doesn't empty iCloud; only an upload shows that there is space again.
        if memory.problem != .iCloudFull || upload == .uploaded { clearProblem() }
        if memory.waitingSince == nil { memory.waitingSince = now }
        sawUpload(upload, now: now)
        ended()
    }

    private func failed(_ failure: Failure, now: Date) {
        Self.logger.error("Backup failed at \(failure.step.rawValue, privacy: .public): \(String(describing: failure.problem), privacy: .public)")
        memory.problem = failure.problem
        memory.problemNeedsBackup = failure.step != .listing
        if memory.failingSince == nil { memory.failingSince = now }
        ended()
    }

    private func ended() {
        memory.runIsUnfinished = false
        runsEnded += 1
    }

    private func clearProblem() {
        memory.problem = nil
        memory.problemNeedsBackup = false
        memory.failingSince = nil
    }

    /// Whether `new` makes `previous` superfluous. With less in it than before, something may have been deleted
    /// by mistake, and then the previous one is the good one.
    private func takesThePlace(_ new: LastBackup, of previous: LastBackup) -> Bool {
        previous.kind == .changes && new.kind == .changes
            && calendar.isDate(previous.date, inSameDayAs: new.date)
            && new.counts.workouts >= previous.counts.workouts
            && new.counts.planDays >= previous.counts.planDays
            && new.counts.bodyMetrics >= previous.counts.bodyMetrics
    }

    // MARK: Looking

    /// Looks whether the last backup is still in the folder and whether it is in iCloud. It also notices that the
    /// folder can't be reached, so that the user needn't wait for the next backup to hear of it.
    public func refresh(now: Date) async {
        guard let start = start() else { return }
        let runsEndedBefore = runsEnded
        let files: [StoredFile]
        do {
            files = try await start.folder.files()
        } catch {
            Self.logger.info("Looking at the backups failed: \(String(describing: error), privacy: .public)")
            guard error.isAboutTheFolder, isCurrent(start), runsEnded == runsEndedBefore else { return }
            memory.problem = error
            memory.problemNeedsBackup = false
            if memory.failingSince == nil { memory.failingSince = now }
            return
        }
        guard isCurrent(start) else { return }
        if runsEnded == runsEndedBefore, memory.problem?.isAboutTheFolder == true, !memory.problemNeedsBackup {
            clearProblem()
        }
        // A backup made meanwhile isn't in this list.
        guard let last = start.last, memory.last?.fileName == last.fileName else { return }
        if let file = files.first(where: { $0.fileName == last.fileName }) {
            sawUpload(file.upload, now: now)
        } else {
            Self.logger.info("The last backup is gone")
            memory.last?.upload = .unknown
            memory.hasChanges = true
        }
    }

    /// The folder told how the last backup stands.
    private func sawUpload(_ upload: UploadState, now: Date) {
        memory.last?.upload = upload
        switch upload {
        case .uploaded:
            memory.waitingSince = nil
            if memory.problem == .iCloudFull, !memory.problemNeedsBackup { clearProblem() }
        case .iCloudFull:
            guard memory.problem == nil else { return }
            memory.problem = .iCloudFull
            memory.failingSince = now
        case .waiting, .unknown:
            break
        }
    }

    // MARK: Removing

    /// Removes the backups that aren't needed any more (`BackupRetention`). What can't be removed now is tried
    /// again the next time.
    public func removeOldFiles() async {
        guard let start = start(), let last = start.last,
              let files = try? await start.folder.files(), isCurrent(start)
        else { return }
        await removeOld(files, last: last.fileName, start)
    }

    private func removeOld(_ files: [StoredFile], last: String, _ start: Start) async {
        let doubtful = memory.doubtful
        let counted = files.map { file in
            doubtful.contains(file.fileName) ? StoredFile(fileName: file.fileName, upload: .unknown) : file
        }
        // A replaced one goes only when what took its place is in iCloud. Which one that was isn't stored, so
        // while any backup of this installation still waits, none of them goes.
        let oneWaits = files.contains { file in
            file.upload != .uploaded && !doubtful.contains(file.fileName)
                && BackupName(fileName: file.fileName)?.install == start.install
        }
        let removable = BackupRetention.removable(
            counted, install: start.install, last: last, replaceable: oneWaits ? [] : memory.replaceable)

        var left = Set(files.map(\.fileName))
        for fileName in removable {
            do {
                try await start.folder.remove(fileName)
                left.remove(fileName)
            } catch {
                Self.logger.info("Removing an old backup failed: \(String(describing: error), privacy: .public)")
            }
            guard isCurrent(start) else { return }
        }
        memory.replaceable.formIntersection(left)
        if !removable.isEmpty { Self.logger.info("Removed old backups: \(files.count - left.count)") }
    }
}

extension BackupProblem {
    /// Whether the folder as a whole can't be used, so that nothing can be said about the files in it.
    var isAboutTheFolder: Bool {
        switch self {
        case .folderMissing, .accessWithdrawn, .notInICloudDrive, .iCloudOff: true
        case .iCloudFull, .phoneFull, .offline, .proofFailed, .other: false
        }
    }
}
