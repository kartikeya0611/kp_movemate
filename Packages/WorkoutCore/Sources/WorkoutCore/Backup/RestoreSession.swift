import Foundation
import OSLog
import SwiftData

/// A restore under way, written down before the store is touched, so that the next launch can tell how it ended.
public struct RestoreRecord: Codable, Equatable, Sendable {
    /// The file being restored. Its checksum is the one the store has once all of it is there.
    var last: LastBackup
    /// The folder it is in, which becomes the backup folder. Both are nil when it is outside iCloud Drive.
    var bookmark: Data?
    var folderName: String?
}

public enum RestoreError: Error, Equatable, Sendable {
    /// After restoring, the store didn't hold what the backup does. The restore counts as unfinished.
    case notAsInBackup
    /// Start new was asked for, but what is in the store may be the user's data.
    case storeIsInUse
}

/// Decides at every launch whether the store holds the user's data, and replaces all of it with a backup.
///
/// The store and `UserDefaults` can't be saved together. So a restore is written down first (`BackupMemory.restore`),
/// then the store is replaced in one save, then everything outside it is put right, and only then is the note removed.
/// If the app is closed in between, the next launch compares the store with the note: it either completes the
/// restore or asks the user again. While the note is there, nothing is backed up and the starter data isn't loaded.
///
/// Nothing here suspends once the store is touched, so no save, backup or plan from Muse can come in between.
///
/// It only changes what is stored. After `restore` and `startNew`, whoever is already running and holds a copy must be told
/// before anything else happens: `PhoneSync` (`forgetWorkouts`), `RestController`, `CardioController`, `MuseConnector` and
/// `BackupRunner` (its folder).
@MainActor
public struct RestoreSession {
    public enum Launch: Equatable, Sendable {
        /// The store holds the user's data, or the starter data is about to be loaded.
        case ready
        /// Nobody has used this app yet: restore, or start new?
        case welcome
        /// The same question, because a restore didn't finish. What is in the store isn't the user's data.
        case welcomeAfterCutOff
    }

    private static let logger = Logger(subsystem: "io.github.kartikeya0611.workout", category: "backup")

    private let context: ModelContext
    private let memory: BackupMemory
    private let defaults: UserDefaults

    public init(context: ModelContext, memory: BackupMemory, defaults: UserDefaults) {
        self.context = context
        self.memory = memory
        self.defaults = defaults
    }

    // MARK: Launch

    /// Call it at launch before anything else reads or changes the store or the settings. If it throws, the store
    /// couldn't be read; `BackupMemory.restoreIsUnfinished` then tells whether it can be the user's data.
    public func settleAtLaunch(now: Date) throws -> Launch {
        if memory.restoreIsUnfinished {
            guard let record = memory.restore,
                  try storeChecksum() == record.last.checksum
            else { return .welcomeAfterCutOff }
            settle(record, now: now)
            return .ready
        }
        // Looked at first, so that somebody who has used the app is never asked, even with everything deleted.
        if defaults.bool(forKey: LaunchSetup.planSeededKey) || memory.startIsChosen { return .ready }
        if try storeIsEmpty() { return .welcome }
        // Data without any note of where it came from: the phone lost power right after a restore, before the settings
        // were saved, or the data is from before these notes existed. The starter data must not be added to it. The
        // plan's note goes last, because only without it is this done again.
        defaults.set(true, forKey: LaunchSetup.historyLoadedKey)
        defaults.set(true, forKey: LaunchSetup.planSeededKey)
        return .ready
    }

    /// Fetched, not counted: see `PlanImporter.seedIfEmpty`.
    private func storeIsEmpty() throws -> Bool {
        func hasNone<Model: PersistentModel>(_: Model.Type) throws -> Bool {
            var descriptor = FetchDescriptor<Model>()
            descriptor.fetchLimit = 1
            return try context.fetch(descriptor).isEmpty
        }
        return try WorkoutSchema.models.allSatisfy { try hasNone($0) }
    }

    // MARK: Restoring

    /// Replaces everything in the store with the backup. `bookmark` and `folderName` are of the folder it is in,
    /// which becomes the backup folder; nil when it isn't in iCloud Drive.
    ///
    /// Ask `canStillRestore` right before, unless the app is at Welcome: this doesn't check again whose data is there.
    ///
    /// When it throws, look at `BackupMemory.restoreIsUnfinished`. False: the old data is still there, and nothing has
    /// changed. True: what is in the store isn't the user's data, so only restoring again or `startNew` may follow.
    public func restore(
        _ candidate: RestoreCandidate, bookmark: Data?, folderName: String?, now: Date
    ) async throws {
        let record = RestoreRecord(
            last: LastBackup(
                fileName: candidate.fileName, date: candidate.header.createdAt, checksum: candidate.checksum,
                counts: candidate.header.counts, kind: BackupName(fileName: candidate.fileName)?.kind ?? .manual,
                upload: .unknown),
            bookmark: bookmark, folderName: folderName)
        let earlierIsUnfinished = memory.restoreIsUnfinished
        memory.restore = record
        do {
            try BackupRestorer.replaceAll(in: context, with: candidate.data)
        } catch {
            // The store is as it was. If an earlier restore had left it unfinished, it still is.
            if !earlierIsUnfinished { memory.restore = nil }
            throw error
        }
        // A fresh context, so what is compared is what was saved.
        guard try BackupReader.readAll(in: ModelContext(context.container)) == candidate.data.sorted() else {
            throw RestoreError.notAsInBackup
        }
        settle(record, now: now)
    }

    /// How `replaceData` ended, and with that what may follow.
    public enum Outcome: Equatable, Sendable {
        /// The store holds the backup.
        case restored
        /// Something of the user's was saved meanwhile, so nothing was touched. Only the way back to the app may follow.
        case dataIsNew
        /// Nothing has changed, and it can be tried again.
        case failed
        /// What is in the store isn't the user's data. Only Welcome may follow, whatever was open before.
        case unfinished
    }

    /// `restore`, if nothing of the user's would be lost by it. `appIsInUse`: the app isn't at Welcome, so what is in the
    /// store may be theirs by now.
    ///
    /// It suspends nowhere: nothing can be saved between the last look at the data and the restore.
    public func replaceData(
        with candidate: RestoreCandidate, bookmark: Data?, folderName: String?, appIsInUse: Bool, now: Date
    ) async -> Outcome {
        do {
            if appIsInUse, try !canStillRestore() {
                Self.logger.notice("Not restored: the data has changed")
                return .dataIsNew
            }
            try await restore(candidate, bookmark: bookmark, folderName: folderName, now: now)
            return .restored
        } catch {
            // Only the kind of error.
            let error = error as NSError
            Self.logger.error("Restoring failed: \(error.domain, privacy: .public) \(error.code, privacy: .public)")
            return memory.restoreIsUnfinished ? .unfinished : .failed
        }
    }

    /// Puts right what is outside the store, once that holds the backup. All of it can be done again, because the app
    /// can be closed after any of these lines; the note goes last.
    private func settle(_ record: RestoreRecord, now: Date) {
        defaults.set(true, forKey: LaunchSetup.planSeededKey)
        defaults.set(true, forKey: LaunchSetup.historyLoadedKey)
        forgetWhatWasAboutTheOldData()
        memory.dataWasRestored(record, now: now)
        memory.restore = nil
    }

    private func forgetWhatWasAboutTheOldData() {
        defaults.removeObject(forKey: ImportUndo.key)
        for key in [
            RestController.storageKey, RestController.endedKey,
            CardioController.countdownKey, CardioController.endedKey,
        ] {
            defaults.removeObject(forKey: key)
        }
        PhoneSync.forgetWorkouts(in: defaults)
        MuseMemory(defaults: defaults).forgetPlanUpdates()
    }

    // MARK: Starting new

    /// The user wants no backup back. After a restore that didn't finish, the store is emptied first. Otherwise it must
    /// be empty already: `storeIsInUse` is thrown and nothing changes if it isn't, because its data may be the user's.
    ///
    /// `LaunchSetup` and `setupFinished` must follow at once, with no `await` in between.
    public func startNew() throws {
        if memory.restoreIsUnfinished {
            try BackupRestorer.removeAll(in: context)
            forgetWhatWasAboutTheOldData()
            memory.dataWasCleared()
        } else if try !storeIsEmpty() {
            throw RestoreError.storeIsInUse
        }
        defaults.set(false, forKey: LaunchSetup.planSeededKey)
        defaults.set(false, forKey: LaunchSetup.historyLoadedKey)
        memory.untouchedChecksum = nil
        memory.untouchedCounts = nil
        memory.startIsChosen = true
        // Last: until here, being closed means being asked again.
        memory.restore = nil
    }

    /// Call it after every `LaunchSetup`. The first time after `startNew`, it notes what the starter data looks like.
    /// Never again after that: from then on what is in the store may be the user's.
    public func setupFinished() throws {
        guard memory.startIsChosen, memory.untouchedChecksum == nil else { return }
        do {
            let data = try BackupReader.readAll(in: context)
            let checksum = try BackupFile.checksum(of: data)
            // The checksum goes last, because only without it is this done again.
            memory.untouchedCounts = data.counts
            memory.untouchedChecksum = checksum
        } catch {
            // No data has this one, so a later launch can't take the user's data for untouched.
            memory.untouchedChecksum = ""
            throw error
        }
    }

    /// Whether the store holds nothing of the user's yet: the starter data or a restored backup, unchanged, and no
    /// unfinished workout. Reads the whole store unless the counts say no already, so don't ask on every redraw.
    public func canStillRestore() throws -> Bool {
        guard let untouched = memory.untouchedChecksum else { return false }
        var unfinished = FetchDescriptor<Workout>(predicate: #Predicate { $0.finishedAt == nil })
        unfinished.fetchLimit = 1
        guard try context.fetch(unfinished).isEmpty else { return false }
        if let counts = memory.untouchedCounts, try storeCounts() != counts { return false }
        return try storeChecksum() == untouched
    }

    /// As `BackupData.counts` of the whole store, without reading any row. Fetched, not counted: see
    /// `PlanImporter.seedIfEmpty`.
    private func storeCounts() throws -> BackupCounts {
        BackupCounts(
            workouts: try context.fetchIdentifiers(
                FetchDescriptor<Workout>(predicate: #Predicate { $0.finishedAt != nil })).count,
            planDays: try context.fetchIdentifiers(FetchDescriptor<PlanDay>()).count,
            bodyMetrics: try context.fetchIdentifiers(FetchDescriptor<BodyMetric>()).count)
    }

    private func storeChecksum() throws -> String {
        try BackupFile.checksum(of: BackupReader.readAll(in: context))
    }
}
