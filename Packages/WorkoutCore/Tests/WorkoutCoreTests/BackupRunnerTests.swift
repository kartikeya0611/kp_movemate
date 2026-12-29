import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct BackupRunnerTests {
    /// 28 December 2026, 11:30 in Kolkata.
    private static let start = Date(timeIntervalSinceReferenceDate: 820_130_400)
    private nonisolated static let allProblems: [BackupProblem] = [
        .folderMissing, .accessWithdrawn, .notInICloudDrive, .iCloudOff, .iCloudFull, .phoneFull, .offline,
        .proofFailed, .other("NSCocoaErrorDomain 1"),
    ]
    private nonisolated static let folderProblems: [BackupProblem] = [
        .folderMissing, .accessWithdrawn, .notInICloudDrive, .iCloudOff,
    ]

    private let context: ModelContext
    private let defaults = InMemoryDefaults()
    private let memory: BackupMemory
    private let folder = MemoryBackupFolder()
    private let runner: BackupRunner

    /// A store with made-up data, 4 finished workouts and 3 body weights in it, and a folder just chosen.
    init() throws {
        context = try makeContext()
        try BackupRestorer.replaceAll(in: context, with: makeFinishedBackupData())
        memory = BackupMemory(defaults: defaults)
        memory.folderChosen(bookmark: Data([1]), name: "Workout Backups")
        memory.hasChanges = true
        runner = try Self.runner(context.container, memory)
        runner.folder = folder
    }

    private static func runner(_ container: ModelContainer, _ memory: BackupMemory) throws -> BackupRunner {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Kolkata"))
        return BackupRunner(container: container, memory: memory, appVersion: "0.1.0", calendar: calendar)
    }

    private func time(hours: Double) -> Date { Self.start.addingTimeInterval(hours * 3600) }
    private func time(days: Double) -> Date { time(hours: days * 24) }

    /// Saves one more body weight, and marks it as the app does after every save.
    private func addWeight(_ kilos: Double = 71) throws {
        context.insert(BodyMetric(measuredAt: Self.start, weightKg: kilos))
        try context.save()
        memory.hasChanges = true
    }

    private func removeAWeight() throws {
        let metric = try #require(try context.fetch(FetchDescriptor<BodyMetric>()).first)
        context.delete(metric)
        try context.save()
        memory.hasChanges = true
    }

    private func removeWeights(of kilos: Double) throws {
        try context.fetch(FetchDescriptor<BodyMetric>()).filter { $0.weightKg == kilos }.forEach(context.delete)
        try context.save()
        memory.hasChanges = true
    }

    private var storeData: BackupData {
        get throws { try BackupReader.readAll(in: ModelContext(context.container)) }
    }

    private func notice(at now: Date) -> BackupNotice? { notice(at: now, memory) }

    private func notice(at now: Date, _ memory: BackupMemory) -> BackupNotice? {
        BackupNotice(
            failingSince: memory.failingSince, waitingSince: memory.waitingSince,
            noFolderSince: memory.noFolderSince, now: now)
    }

    // MARK: Making one

    @Test func theFirstBackupIsWrittenAndProved() async throws {
        #expect(await runner.run(.finished, now: Self.start) == .written)

        let name = try #require(await folder.names.first)
        #expect(await folder.calls == [.files, .write(name), .read(name), .files])
        let file = try BackupFile.read(try #require(await folder.bytes(of: name)))
        #expect(file.data == (try storeData))
        #expect(file.header.appVersion == "0.1.0")
        #expect(BackupName(fileName: name)
            == BackupName(date: Self.start, workouts: 4, kind: .finished, install: memory.install))

        #expect(memory.last == LastBackup(
            fileName: name, date: Self.start, checksum: file.header.checksum, counts: file.data.counts,
            kind: .finished, upload: .waiting))
        #expect(memory.hasChanges == false)
        #expect(memory.finishedCount == 4)
        #expect(memory.waitingSince == Self.start)
        #expect(memory.problem == nil)
    }

    @Test func onlyTheFirstAndManualOnesAreProved() async throws {
        _ = await runner.run(.finished, now: Self.start)
        try addWeight()
        await folder.forgetCalls()
        #expect(await runner.run(.finished, now: time(hours: 1)) == .written)
        #expect(await folder.calls.contains { if case .read = $0 { true } else { false } } == false)

        try addWeight()
        #expect(await runner.run(.manual, now: time(hours: 2)) == .written)
        let name = try #require(await folder.written.last)
        #expect(await folder.calls.contains(.read(name)))
    }

    @Test func unchangedDataIsNotWrittenAgain() async throws {
        _ = await runner.run(.finished, now: Self.start)
        let name = try #require(await folder.names.first)
        await folder.forgetCalls()

        #expect(await runner.run(.changes, now: time(hours: 1)) == .upToDate)
        #expect(await folder.calls == [.files])
        // By hand, the file that is there is proved again.
        #expect(await runner.run(.manual, now: time(hours: 2)) == .upToDate)
        #expect(await folder.calls == [.files, .files, .read(name)])
        #expect(memory.last?.date == Self.start)
        #expect(memory.hasChanges == false)
    }

    @Test func aFileThatIsGoneIsWrittenAgain() async throws {
        _ = await runner.run(.finished, now: Self.start)
        await folder.setUpload(.uploaded)
        await runner.refresh(now: time(hours: 1))
        #expect(memory.last?.upload == .uploaded)
        await folder.lose(try #require(memory.last?.fileName))

        await runner.refresh(now: time(hours: 2))
        #expect(memory.hasChanges)
        // It isn't in iCloud any more.
        #expect(memory.last?.upload == .unknown)
        #expect(await runner.run(.changes, now: time(hours: 2)) == .written)
        #expect(await folder.names == [try #require(memory.last?.fileName)])
        #expect(memory.hasChanges == false)
    }

    @Test func aNameIsNeverTakenTwice() async throws {
        for _ in 0..<3 {
            try addWeight()
            #expect(await runner.run(.changes, now: Self.start) == .written)
        }
        let dates = await folder.names.compactMap { BackupName(fileName: $0)?.date }
        #expect(dates == [0, 1, 2].map { Self.start.addingTimeInterval($0) })
    }

    @Test func withoutAFolderNothingHappensAndTheChangeStaysOwed() async {
        runner.folder = nil
        #expect(await runner.run(.finished, now: Self.start) == .failed)
        await runner.refresh(now: Self.start)
        await runner.removeOldFiles()
        #expect(memory.hasChanges)
        #expect(memory.problem == nil)
        #expect(memory.failingSince == nil)
    }

    // MARK: Data that isn't the user's yet

    @Test func untouchedDataIsOnlyBackedUpByHand() async throws {
        memory.untouchedChecksum = try BackupFile.checksum(of: try storeData)
        #expect(await runner.run(.changes, now: Self.start) == .upToDate)
        #expect(await runner.run(.finished, now: Self.start) == .upToDate)
        #expect(await folder.calls.isEmpty)
        #expect(memory.last == nil)
        #expect(memory.hasChanges == false)

        #expect(await runner.run(.manual, now: Self.start) == .written)
        try addWeight()
        #expect(await runner.run(.changes, now: time(hours: 1)) == .written)
    }

    /// After a restore the data is untouched too, but its file must be there.
    @Test func aRestoredBackupWhoseFileIsGoneIsWrittenAgain() async throws {
        _ = await runner.run(.manual, now: Self.start)
        memory.untouchedChecksum = memory.last?.checksum
        memory.renewInstall()
        #expect(await runner.run(.changes, now: time(hours: 1)) == .upToDate)
        #expect(await folder.names.count == 1)

        await folder.lose(try #require(memory.last?.fileName))
        await runner.refresh(now: time(hours: 2))
        #expect(await runner.run(.changes, now: time(hours: 2)) == .written)
        #expect(await folder.names == [try #require(memory.last?.fileName)])
    }

    /// The user asked for it, so it is made as soon as it can be, though nothing of theirs is in it yet.
    @Test func aBackupOfStarterDataAskedForInVainIsMadeByTheNextRun() async throws {
        memory.untouchedChecksum = try BackupFile.checksum(of: try storeData)
        await folder.fail(.write, with: .phoneFull)
        #expect(await runner.run(.manual, now: Self.start) == .failed)
        #expect(await runner.run(.changes, now: time(days: 3)) == .failed)
        #expect(notice(at: time(days: 3)) == .stopped)

        await folder.fail(.write, with: nil)
        #expect(await runner.run(.changes, now: time(days: 4)) == .written)
        #expect(memory.problem == nil)
        #expect(notice(at: time(days: 4)) == nil)
        #expect(memory.hasChanges == false)
        #expect(memory.isRequested == false)
    }

    /// Restored from a folder outside iCloud Drive, so the only backup is one that would be lost with the phone.
    private func restoreAndChooseAFolder() throws {
        memory.untouchedChecksum = try BackupFile.checksum(of: try storeData)
        memory.noFolderSince = Self.start
        memory.folderChosen(bookmark: Data([2]), name: "Workout Backups")
    }

    @Test func restoredDataIsOwedABackupInTheNewFolderUntilItIsMade() async throws {
        try restoreAndChooseAFolder()
        await folder.fail(.write, with: .phoneFull)
        #expect(await runner.run(.manual, now: Self.start) == .failed)
        for day in 1...5 {
            let now = time(days: Double(day))
            await runner.refresh(now: now)
            #expect(await runner.run(.changes, now: now) == .failed)
            #expect(memory.problem == .phoneFull)
            #expect(memory.hasChanges)
            #expect(notice(at: now) == (day < 3 ? nil : .stopped))
        }

        await folder.fail(.write, with: nil)
        #expect(await runner.run(.changes, now: time(days: 6)) == .written)
        #expect(memory.problem == nil)
    }

    @Test func restoredDataIsStillOwedABackupAfterThePassingProblemThatStoppedIt() async throws {
        try restoreAndChooseAFolder()
        await folder.fail(.files, with: .iCloudOff)
        #expect(await runner.run(.manual, now: Self.start) == .failed)
        await folder.fail(.files, with: nil)
        await runner.refresh(now: time(hours: 1))
        #expect(memory.problem == nil)
        #expect(memory.hasChanges)

        #expect(await runner.run(.changes, now: time(hours: 1)) == .written)
        #expect(await folder.names.count == 1)
    }

    @Test func aBackupByHandCutOffByTheAppClosingIsMadeAtTheNextLaunch() async throws {
        try restoreAndChooseAFolder()
        await folder.hold(.files)
        async let outcome = runner.run(.manual, now: Self.start)
        await folder.arrival(of: .files)
        let laterMemory = BackupMemory(defaults: defaults.copy())
        await folder.release(.files)
        _ = await outcome

        let laterRunner = try Self.runner(context.container, laterMemory)
        let laterFolder = MemoryBackupFolder()
        laterRunner.folder = laterFolder
        #expect(laterMemory.hasChanges)
        #expect(await laterRunner.run(.changes, now: time(hours: 1)) == .written)
        #expect(await laterFolder.names.count == 1)
        #expect(laterMemory.problem == nil)
    }

    /// The file was written, but in the folder the user has just replaced.
    @Test func aBackupByHandIsStillOwedWhenAnotherFolderIsChosenAtItsEnd() async throws {
        try restoreAndChooseAFolder()
        await folder.hold(.write)
        async let outcome = runner.run(.manual, now: Self.start)
        await folder.arrival(of: .write)
        await folder.hold(.files)
        await folder.release(.write)
        await folder.arrival(of: .files)
        #expect(memory.last != nil)
        let newFolder = MemoryBackupFolder()
        memory.folderChosen(bookmark: Data([3]), name: "Other")
        runner.folder = newFolder
        await folder.release(.files)
        #expect(await outcome == .failed)

        #expect(await runner.run(.changes, now: time(hours: 1)) == .written)
        #expect(await newFolder.names.count == 1)
    }

    /// The only change was taken back, and nobody asked for a backup. Nothing is owed, so backups haven't stopped.
    @Test func aProblemEndsWhenTheDataIsUntouchedAgain() async throws {
        memory.untouchedChecksum = try BackupFile.checksum(of: try storeData)
        try addWeight()
        await folder.fail(.write, with: .phoneFull)
        #expect(await runner.run(.changes, now: Self.start) == .failed)
        try removeWeights(of: 71)

        #expect(await runner.run(.changes, now: time(days: 1)) == .upToDate)
        #expect(memory.problem == nil)
        #expect(memory.failingSince == nil)
        #expect(await folder.names.isEmpty)
    }

    @Test func aMissingFolderIsShownAlsoWhileTheDataIsUntouched() async throws {
        memory.untouchedChecksum = try BackupFile.checksum(of: try storeData)
        await folder.fail(.files, with: .folderMissing)
        await runner.refresh(now: Self.start)
        #expect(await runner.run(.changes, now: time(days: 1)) == .upToDate)
        #expect(memory.problem == .folderMissing)
        #expect(memory.failingSince == Self.start)
    }

    // MARK: Changes that must not be forgotten

    @Test(arguments: [MemoryBackupFolder.Step.write, .read, .files])
    func aSaveDuringABackupIsOwedAfterIt(step: MemoryBackupFolder.Step) async throws {
        await folder.hold(step)
        async let outcome = runner.run(.finished, now: Self.start)
        await folder.arrival(of: step)
        try addWeight()
        await folder.release(step)

        #expect(await outcome == .written)
        #expect(memory.hasChanges)
        #expect(await runner.run(.changes, now: time(hours: 1)) == .written)
        #expect(await folder.names.count == 2)
    }

    /// The mark is taken away before reading, so it has to come back when the app is closed before the end.
    @Test func aBackupCutOffByTheAppClosingIsOwedAtTheNextLaunch() async throws {
        await folder.hold(.write)
        async let outcome = runner.run(.finished, now: Self.start)
        await folder.arrival(of: .write)
        let laterMemory = BackupMemory(defaults: defaults.copy())
        await folder.release(.write)
        _ = await outcome

        let laterRunner = try Self.runner(context.container, laterMemory)
        #expect(laterMemory.hasChanges)
        laterRunner.folder = folder
        #expect(await laterRunner.run(.changes, now: time(hours: 1)) == .written)

        // One that ended leaves nothing behind.
        _ = try Self.runner(context.container, memory)
        #expect(memory.hasChanges == false)
    }

    /// Every backup is cut off, each in a launch of its own, so none of them ever fails or works.
    @Test func backupsThatAreAlwaysCutOffAreNoticedAfterThreeDays() async throws {
        var (memory, defaults) = (memory, defaults)
        for day in 0..<4 {
            let now = time(days: Double(day))
            let runner = try Self.runner(context.container, memory)
            let folder = MemoryBackupFolder()
            runner.folder = folder
            await runner.refresh(now: now)
            #expect(notice(at: now, memory) == (day < 3 ? nil : .stopped))
            if day > 0 {
                #expect(memory.failingSince == Self.start)
                #expect(memory.problem?.advice == "Something went wrong. The app will try again.")
            }

            await folder.hold(.write)
            async let outcome = runner.run(.finished, now: now)
            await folder.arrival(of: .write)
            defaults = defaults.copy()
            await folder.release(.write)
            _ = await outcome
            memory = BackupMemory(defaults: defaults)
        }

        let runner = try Self.runner(context.container, memory)
        runner.folder = folder
        #expect(await runner.run(.finished, now: time(days: 4)) == .written)
        #expect(memory.problem == nil)
        #expect(memory.failingSince == nil)
    }

    /// The app can stay open for days, waiting for a folder that never answers.
    @Test func aBackupThatNeverEndsIsNoticedAfterThreeDays() async throws {
        await folder.hold(.write)
        async let outcome = runner.run(.finished, now: Self.start)
        await folder.arrival(of: .write)
        // The app was only asleep for a while.
        await runner.refresh(now: time(hours: 8))
        #expect(memory.problem == nil)

        await runner.refresh(now: time(days: 3))
        #expect(memory.problem != nil)
        #expect(notice(at: time(days: 3)) == .stopped)

        await folder.release(.write)
        #expect(await outcome == .written)
        #expect(memory.problem == nil)
        #expect(memory.failingSince == nil)
    }

    @Test func aStuckBackupStartedUnderAWrongClockIsNoticedToo() async throws {
        await folder.hold(.write)
        async let outcome = runner.run(.finished, now: time(days: 365))
        await folder.arrival(of: .write)
        await runner.refresh(now: Self.start)
        await runner.refresh(now: time(days: 3))
        #expect(memory.failingSince == Self.start)
        #expect(notice(at: time(days: 3)) == .stopped)
        await folder.release(.write)
        _ = await outcome
    }

    // MARK: While a restore isn't completed

    private var record: RestoreRecord {
        RestoreRecord(last: LastBackup(
            fileName: "a", date: Self.start, checksum: "00", counts: BackupCounts(workouts: 1, planDays: 1, bodyMetrics: 1),
            kind: .finished, upload: .unknown))
    }

    /// The store may hold neither the user's data nor the backup. That must never become the newest backup.
    @Test(arguments: [BackupKind.finished, .changes, .manual], [true, false])
    func nothingIsBackedUpOrRemovedWhileARestoreIsUnfinished(kind: BackupKind, isReadable: Bool) async throws {
        for day in 0..<33 {
            let name = BackupName(date: time(days: Double(day)), workouts: 4, kind: .finished, install: memory.install)
            await folder.add(name.fileName)
        }
        let newest = try #require(await folder.names.last)
        memory.last = LastBackup(
            fileName: newest, date: time(days: 32), checksum: "00",
            counts: BackupCounts(workouts: 4, planDays: 3, bodyMetrics: 3), kind: .finished, upload: .uploaded)
        if isReadable {
            memory.restore = record
        } else {
            defaults.set(Data("nonsense".utf8), forKey: BackupMemory.Key.restore.rawValue)
        }

        #expect(await runner.run(kind, now: time(days: 40)) == .failed)
        await runner.removeOldFiles()
        #expect(await folder.calls.isEmpty)
        #expect(memory.problem == nil)
        #expect(memory.failingSince == nil)
        #expect(memory.hasChanges)

        // Nothing but the restore held them back.
        memory.restore = nil
        await runner.removeOldFiles()
        #expect(await folder.names.count == 30)
        #expect(await runner.run(kind, now: time(days: 40)) == .written)
    }

    @Test func aBackupUnderWayWhenARestoreBeginsIsCutShort() async throws {
        await folder.hold(.files)
        async let outcome = runner.run(.finished, now: Self.start)
        await folder.arrival(of: .files)
        memory.restore = record
        await folder.release(.files)
        #expect(await outcome == .failed)
        #expect(await folder.names.isEmpty)
        #expect(memory.problem == nil)
        #expect(memory.last == nil)
    }

    // MARK: Problems

    @Test(arguments: allProblems, [MemoryBackupFolder.Step.files, .write, .read])
    func aProblemIsKeptWithItsFirstDateUntilABackupWorks(
        problem: BackupProblem, step: MemoryBackupFolder.Step
    ) async throws {
        await folder.fail(step, with: problem)
        #expect(await runner.run(.finished, now: Self.start) == .failed)
        #expect(await runner.run(.finished, now: time(days: 1)) == .failed)
        #expect(memory.problem == problem)
        #expect(memory.failingSince == Self.start)
        #expect(memory.hasChanges)
        #expect(memory.last == nil)
        #expect(await folder.removed.isEmpty)

        await folder.fail(step, with: nil)
        #expect(await runner.run(.finished, now: time(days: 2)) == .written)
        #expect(memory.problem == nil)
        #expect(memory.failingSince == nil)
        #expect(memory.hasChanges == false)
    }

    /// The change that couldn't be backed up was taken back, so the last backup holds everything again.
    @Test func beingUpToDateAlsoEndsAProblem() async throws {
        _ = await runner.run(.finished, now: Self.start)
        try addWeight()
        await folder.fail(.write, with: .phoneFull)
        #expect(await runner.run(.changes, now: time(hours: 1)) == .failed)
        try removeWeights(of: 71)

        #expect(await runner.run(.changes, now: time(hours: 2)) == .upToDate)
        #expect(memory.problem == nil)
        #expect(memory.failingSince == nil)
    }

    @Test func aBackupThatFailsItsProofIsAProblemAndTheNextOneIsProvedToo() async throws {
        await folder.damageFiles(true)
        #expect(await runner.run(.finished, now: Self.start) == .failed)
        #expect(memory.problem == .proofFailed)
        #expect(memory.last == nil)
        #expect(await folder.names.count == 1)

        await folder.damageFiles(false)
        #expect(await runner.run(.changes, now: time(hours: 1)) == .written)
        #expect(memory.problem == nil)

        // Not the first in the folder any more.
        try addWeight()
        await folder.damageFiles(true)
        #expect(await runner.run(.manual, now: time(hours: 2)) == .failed)
        #expect(await runner.run(.changes, now: time(hours: 3)) == .failed)
        #expect(memory.problem == .proofFailed)
        #expect(memory.failingSince == time(hours: 2))
    }

    /// "Back up now" finds that the file of the last backup went bad. Having the same data mustn't hide that.
    @Test func aLastBackupFoundDamagedIsWrittenAnew() async throws {
        _ = await runner.run(.finished, now: Self.start)
        let bad = try #require(memory.last?.fileName)
        await folder.damage(bad)

        #expect(await runner.run(.manual, now: time(hours: 1)) == .failed)
        #expect(memory.problem == .proofFailed)
        #expect(memory.hasChanges)
        #expect(await runner.run(.changes, now: time(hours: 2)) == .written)
        #expect(await folder.names.count == 2)
        #expect(memory.last?.fileName != bad)
        #expect(memory.problem == nil)
    }

    /// The file is a whole and sound backup, but of other data.
    @Test func aLastBackupThatHoldsOtherDataIsWrittenAnew() async throws {
        _ = await runner.run(.finished, now: Self.start)
        let name = try #require(memory.last?.fileName)
        await folder.lose(name)
        await folder.add(name, bytes: try makeBackupFile(makeBackupData(workouts: 3), at: Self.start).bytes)

        #expect(await runner.run(.manual, now: time(hours: 1)) == .failed)
        #expect(memory.problem == .proofFailed)
        #expect(await runner.run(.changes, now: time(hours: 2)) == .written)
        #expect(memory.last?.fileName != name)
    }

    /// The backup is safely in iCloud. Only checking it once more has to wait for the internet.
    @Test func notReachingAGoodBackupToProveItIsNotAProblem() async throws {
        await folder.setNewUpload(.uploaded)
        _ = await runner.run(.finished, now: Self.start)
        await folder.fail(.read, with: .offline)
        #expect(await runner.run(.manual, now: time(hours: 1)) == .failed)
        #expect(memory.problem == nil)
        #expect(memory.failingSince == nil)

        // The check is still owed, and that isn't a problem either.
        #expect(await runner.run(.changes, now: time(hours: 2)) == .failed)
        #expect(memory.problem == nil)
        await folder.fail(.read, with: nil)
        #expect(await runner.run(.changes, now: time(hours: 3)) == .upToDate)
        #expect(memory.isRequested == false)
    }

    /// "Back up now" promises a proof. When that one failed, the next backup makes good on it, also an automatic one.
    @Test(arguments: [true, false])
    func aBackupAskedForIsProvedByTheAutomaticOneThatMakesUpForIt(fileIsThere: Bool) async throws {
        _ = await runner.run(.finished, now: Self.start)
        if !fileIsThere { try addWeight() }
        await folder.fail(.read, with: .other("NSCocoaErrorDomain 1"))
        #expect(await runner.run(.manual, now: time(hours: 1)) == .failed)
        #expect(memory.isRequested)

        await folder.forgetCalls()
        #expect(await runner.run(.changes, now: time(hours: 2)) == .failed)
        #expect(memory.isRequested)

        await folder.fail(.read, with: nil)
        await folder.forgetCalls()
        #expect(await runner.run(.changes, now: time(hours: 3)) == (fileIsThere ? .upToDate : .written))
        #expect(await folder.calls.contains(.read(try #require(memory.last?.fileName))))
        #expect(memory.isRequested == false)
        #expect(memory.problem == nil)
    }

    // MARK: Another folder

    /// The app is closed right after the user chose a folder, before the first backup into it has begun.
    @Test func aRequestedBackupIsMadeAndProvedAfterARelaunch() async throws {
        memory.untouchedChecksum = try BackupFile.checksum(of: try storeData)
        memory.hasChanges = false
        memory.requestBackup()

        let laterMemory = BackupMemory(defaults: defaults.copy())
        let laterRunner = try Self.runner(context.container, laterMemory)
        laterRunner.folder = folder
        #expect(laterMemory.hasChanges)
        #expect(await laterRunner.run(.changes, now: Self.start) == .written)
        let name = try #require(laterMemory.last?.fileName)
        #expect(await folder.calls.contains(.read(name)))
        #expect(laterMemory.isRequested == false)
    }

    /// The automatic backup that is cut short knows nothing of the wish that came with the new folder.
    @Test func aBackupRequestedDuringAnAutomaticOneStaysOwed() async throws {
        await folder.hold(.files)
        async let outcome = runner.run(.changes, now: Self.start)
        await folder.arrival(of: .files)
        memory.folderChosen(bookmark: Data([2]), name: "Other")
        memory.requestBackup()
        runner.folder = MemoryBackupFolder()
        await folder.release(.files)
        #expect(await outcome == .failed)
        #expect(memory.isRequested)
        #expect(memory.hasChanges)
    }

    /// Review Focus 4.
    @Test func aNewFolderGetsABackupOfUnchangedDataAndTheOldOneIsLeftAlone() async throws {
        _ = await runner.run(.finished, now: Self.start)
        await folder.forgetCalls()
        let newFolder = MemoryBackupFolder()
        memory.folderChosen(bookmark: Data([2]), name: "Other")
        runner.folder = newFolder

        #expect(await runner.run(.changes, now: time(hours: 1)) == .written)
        await runner.refresh(now: time(hours: 1))
        await runner.removeOldFiles()
        #expect(await newFolder.names.count == 1)
        #expect(await newFolder.calls.contains { if case .read = $0 { true } else { false } })
        #expect(await folder.calls.isEmpty)
    }

    @Test(arguments: [MemoryBackupFolder.Step.files, .write, .read], [nil, BackupProblem.phoneFull])
    func aFolderChosenDuringABackupCutsItShort(
        step: MemoryBackupFolder.Step, problem: BackupProblem?
    ) async throws {
        await folder.hold(step)
        await folder.fail(step, with: problem)
        async let outcome = runner.run(.finished, now: Self.start)
        await folder.arrival(of: step)
        let newFolder = MemoryBackupFolder()
        memory.folderChosen(bookmark: Data([2]), name: "Other")
        runner.folder = newFolder
        await folder.release(step)

        #expect(await outcome == .failed)
        #expect(memory.hasChanges)
        #expect(memory.last == nil)
        #expect(memory.problem == nil)
        #expect(memory.failingSince == nil)
        #expect(memory.waitingSince == nil)
        #expect(await newFolder.calls.isEmpty)
        #expect(await folder.removed.isEmpty)
    }

    @Test func aFolderChosenWhileABackupRemovesOldFilesCutsItShort() async throws {
        try await makeDailyBackups(30)
        try addWeight()
        await folder.hold(.remove)
        async let outcome = runner.run(.finished, now: time(days: 30))
        await folder.arrival(of: .remove)
        memory.folderChosen(bookmark: Data([2]), name: "Other")
        runner.folder = MemoryBackupFolder()
        await folder.release(.remove)

        #expect(await outcome == .failed)
        #expect(memory.hasChanges)
        #expect(memory.last == nil)
    }

    @Test func aFolderChosenDuringARefreshIsNotJudgedByTheOldOne() async throws {
        _ = await runner.run(.finished, now: Self.start)
        await folder.fail(.files, with: .folderMissing)
        await folder.hold(.files)
        async let refreshing: Void = runner.refresh(now: time(hours: 1))
        await folder.arrival(of: .files)
        memory.folderChosen(bookmark: Data([2]), name: "Other")
        runner.folder = MemoryBackupFolder()
        await folder.release(.files)
        await refreshing

        #expect(memory.problem == nil)
        #expect(memory.failingSince == nil)
    }

    @Test func aFolderChosenWhileOldFilesGoStopsThat() async throws {
        try await makeDailyBackups(33, removing: false)
        await folder.hold(.remove)
        async let removing: Void = runner.removeOldFiles()
        await folder.arrival(of: .remove)
        runner.folder = MemoryBackupFolder()
        await folder.release(.remove)
        await removing
        #expect(await folder.removed.count == 1)
    }

    // MARK: Is it in iCloud?

    /// Review Focus 1.
    @Test func backupsThatNeverReachICloudAreNoticedAfterThreeDays() async throws {
        for day in 0..<5 {
            try addWeight()
            #expect(await runner.run(.finished, now: time(days: Double(day))) == .written)
            await runner.refresh(now: time(days: Double(day)))
            #expect(memory.waitingSince == Self.start)
            #expect(notice(at: time(days: Double(day))) == (day < 3 ? nil : .notReachingICloud))
        }

        // An older one going up isn't enough.
        await folder.setUpload(.uploaded, of: await folder.names.first)
        await runner.refresh(now: time(days: 4))
        #expect(notice(at: time(days: 4)) == .notReachingICloud)

        await folder.setUpload(.uploaded)
        await runner.refresh(now: time(days: 4))
        #expect(memory.last?.upload == .uploaded)
        #expect(memory.waitingSince == nil)
        #expect(notice(at: time(days: 4)) == nil)
    }

    @Test func anUnknownUploadStateCountsAsWaiting() async throws {
        await folder.setNewUpload(.unknown)
        _ = await runner.run(.finished, now: Self.start)
        await runner.refresh(now: time(days: 3))
        #expect(memory.last?.upload == .unknown)
        #expect(notice(at: time(days: 3)) == .notReachingICloud)
    }

    @Test func aBackupMadeDuringARefreshIsNotJudgedByIt() async throws {
        await folder.setNewUpload(.uploaded)
        _ = await runner.run(.finished, now: Self.start)
        await folder.setNewUpload(.waiting)
        try addWeight()

        // It has seen the first backup uploaded, and tells so after the second was made.
        await folder.hold(.files)
        async let refreshing: Void = runner.refresh(now: time(hours: 1))
        await folder.arrival(of: .files)
        _ = await runner.run(.finished, now: time(hours: 1))
        await folder.release(.files)
        await refreshing

        #expect(memory.last?.upload == .waiting)
        #expect(memory.waitingSince == time(hours: 1))
        #expect(memory.hasChanges == false)
    }

    @Test func aFullICloudIsAProblemUntilTheBackupIsUploaded() async throws {
        await folder.setNewUpload(.iCloudFull)
        _ = await runner.run(.finished, now: Self.start)
        #expect(memory.problem == .iCloudFull)
        #expect(memory.failingSince == Self.start)

        // Neither another backup that stays on the phone nor being up to date hides since when.
        try addWeight()
        #expect(await runner.run(.finished, now: time(days: 1)) == .written)
        #expect(await runner.run(.changes, now: time(days: 2)) == .upToDate)
        await runner.refresh(now: time(days: 3))
        #expect(memory.problem == .iCloudFull)
        #expect(notice(at: time(days: 3)) == .stopped)

        // iOS tries again, which isn't there yet.
        await folder.setUpload(.waiting)
        await runner.refresh(now: time(days: 3))
        #expect(await runner.run(.changes, now: time(days: 3)) == .upToDate)
        #expect(memory.problem == .iCloudFull)

        await folder.setUpload(.uploaded)
        await runner.refresh(now: time(days: 3))
        #expect(memory.problem == nil)
        #expect(memory.failingSince == nil)
    }

    @Test func aBackupThatIsNoLongerInICloudIsNoticedAfterThreeDays() async throws {
        await folder.setNewUpload(.uploaded)
        _ = await runner.run(.finished, now: Self.start)
        #expect(memory.waitingSince == nil)
        await folder.setUpload(.waiting)
        await runner.refresh(now: time(days: 1))
        await runner.refresh(now: time(days: 4))
        #expect(memory.waitingSince == time(days: 1))
        #expect(notice(at: time(days: 4)) == .notReachingICloud)

        await folder.setUpload(.uploaded)
        await runner.refresh(now: time(days: 4))
        #expect(notice(at: time(days: 4)) == nil)
    }

    /// A new file waits at first, and only later iOS says that there is no space for it either.
    @Test func newBackupsDoNotHideThatICloudIsFull() async throws {
        for day in 0..<4 {
            let now = time(days: Double(day))
            try addWeight()
            #expect(await runner.run(.finished, now: now) == .written)
            #expect(memory.problem == (day == 0 ? nil : .iCloudFull))
            await folder.setUpload(.iCloudFull)
            await runner.refresh(now: now)
            #expect(memory.failingSince == Self.start)
        }
        #expect(notice(at: time(days: 3)) == .stopped)
    }

    // MARK: Looking at the folder

    @Test(arguments: folderProblems)
    func aRefreshNoticesThatTheFolderIsGoneAndThatItIsBack(problem: BackupProblem) async throws {
        await folder.setNewUpload(.uploaded)
        _ = await runner.run(.finished, now: Self.start)
        let last = memory.last
        await folder.fail(.files, with: problem)
        await runner.refresh(now: time(days: 1))
        await runner.refresh(now: time(days: 4))
        #expect(memory.problem == problem)
        #expect(memory.failingSince == time(days: 1))
        #expect(notice(at: time(days: 4)) == .stopped)
        // Not being able to look doesn't mean that the file is gone.
        #expect(memory.last == last)
        #expect(memory.hasChanges == false)

        await folder.fail(.files, with: nil)
        try addWeight()
        await runner.refresh(now: time(days: 5))
        #expect(memory.problem == nil)
        #expect(memory.failingSince == nil)
        #expect(memory.hasChanges)
    }

    @Test(arguments: [BackupProblem.offline, .other("NSCocoaErrorDomain 1")])
    func aRefreshThatFailsOtherwiseChangesNothing(problem: BackupProblem) async throws {
        _ = await runner.run(.finished, now: Self.start)
        let last = memory.last
        await folder.fail(.files, with: problem)
        await runner.refresh(now: time(days: 1))
        #expect(memory.problem == nil)
        #expect(memory.failingSince == nil)
        #expect(memory.last == last)
        #expect(memory.hasChanges == false)
    }

    /// A folder that can be looked at but not written to: looking mustn't hide each day that backups have stopped.
    @Test(arguments: allProblems)
    func aProblemWithWritingIsNotEndedByLooking(problem: BackupProblem) async throws {
        await folder.setNewUpload(.uploaded)
        _ = await runner.run(.finished, now: Self.start)
        try addWeight()
        await folder.fail(.write, with: problem)
        for day in 1...4 {
            await runner.refresh(now: time(days: Double(day)))
            #expect(await runner.run(.changes, now: time(days: Double(day))) == .failed)
        }
        await runner.refresh(now: time(days: 4))
        #expect(memory.problem == problem)
        #expect(memory.failingSince == time(days: 1))
        #expect(notice(at: time(days: 4)) == .stopped)
    }

    /// The folder can't be reached for a moment every second day. That passes, but writing never works.
    @Test(arguments: [true, false])
    func aPassingProblemWithTheFolderDoesNotHideOneWithWriting(seenByRefresh: Bool) async throws {
        await folder.setNewUpload(.uploaded)
        _ = await runner.run(.finished, now: Self.start)
        try addWeight()
        await folder.fail(.write, with: .phoneFull)
        for day in stride(from: 1.0, through: 5, by: 2) {
            await runner.refresh(now: time(days: day))
            #expect(await runner.run(.changes, now: time(days: day)) == .failed)
            await folder.fail(.files, with: .iCloudOff)
            if seenByRefresh {
                await runner.refresh(now: time(days: day + 1))
            } else {
                #expect(await runner.run(.changes, now: time(days: day + 1)) == .failed)
            }
            #expect(memory.problem == .iCloudOff)
            await folder.fail(.files, with: nil)
        }
        await runner.refresh(now: time(days: 7))
        #expect(await runner.run(.changes, now: time(days: 7)) == .failed)
        #expect(memory.problem == .phoneFull)
        #expect(memory.failingSince == time(days: 1))
        #expect(notice(at: time(days: 7)) == .stopped)
    }

    /// While the folder can't be reached that is what to fix first. Then the older problem is still there.
    @Test(arguments: [true, false])
    func theProblemWithWritingIsShownAgainOnceTheFolderIsBack(seenByRefresh: Bool) async throws {
        await folder.fail(.write, with: .phoneFull)
        #expect(await runner.run(.finished, now: Self.start) == .failed)
        await folder.fail(.files, with: .iCloudOff)
        if seenByRefresh {
            await runner.refresh(now: time(days: 1))
        } else {
            #expect(await runner.run(.changes, now: time(days: 1)) == .failed)
        }
        #expect(memory.problem == .iCloudOff)

        await folder.fail(.files, with: nil)
        await runner.refresh(now: time(days: 3))
        #expect(memory.problem == .phoneFull)
        #expect(memory.failingSince == Self.start)
        #expect(notice(at: time(days: 3)) == .stopped)
    }

    /// The phone's clock was a year ahead when it began. The line mustn't wait for that date.
    @Test(arguments: [true, false])
    func aDateFromAWrongClockIsPutRight(byRefresh: Bool) async throws {
        try addWeight()
        await folder.fail(.write, with: .phoneFull)
        #expect(await runner.run(.changes, now: time(days: 365)) == .failed)
        memory.waitingSince = time(days: 365)
        memory.noFolderSince = time(days: 365)

        if byRefresh {
            await runner.refresh(now: Self.start)
        } else {
            #expect(await runner.run(.changes, now: Self.start) == .failed)
        }
        #expect(memory.failingSince == Self.start)
        #expect(memory.waitingSince == Self.start)
        #expect(memory.noFolderSince == Self.start)
    }

    @Test func aRefreshFromBeforeAFailureDoesNotHideIt() async throws {
        await folder.hold(.files)
        async let refreshing: Void = runner.refresh(now: Self.start)
        await folder.arrival(of: .files)
        await folder.fail(.files, with: .folderMissing)
        #expect(await runner.run(.finished, now: Self.start) == .failed)
        await folder.release(.files)
        await refreshing
        #expect(memory.problem == .folderMissing)
    }

    // MARK: Removing

    /// One backup a day, each with a body weight more than the one before and in iCloud at once.
    private func makeDailyBackups(_ count: Int, removing: Bool = true) async throws {
        await folder.setNewUpload(removing ? .uploaded : .waiting)
        for day in 0..<count {
            try addWeight()
            #expect(await runner.run(.finished, now: time(days: Double(day))) == .written)
        }
        await folder.setUpload(.uploaded)
    }

    @Test func onlyThirtyAreKept() async throws {
        try await makeDailyBackups(32)
        #expect(await folder.names.count == 30)
        #expect(await folder.removed == Array(await folder.written.prefix(2)))
    }

    @Test func aSecondBackupOfTheDayReplacesTheFirstOnceItIsUploaded() async throws {
        await folder.setNewUpload(.uploaded)
        #expect(await runner.run(.changes, now: Self.start) == .written)
        let first = try #require(memory.last?.fileName)
        await folder.setNewUpload(.waiting)
        try addWeight()
        #expect(await runner.run(.changes, now: time(hours: 1)) == .written)
        await runner.removeOldFiles()
        #expect(await folder.names.count == 2)
        #expect(memory.replaceable == [first])

        await folder.setUpload(.uploaded)
        await runner.removeOldFiles()
        #expect(await folder.names == [try #require(memory.last?.fileName)])
        #expect(memory.replaceable.isEmpty)
    }

    /// The third is newer and in iCloud, but it holds less, so it doesn't stand in for the second.
    @Test func onlyTheBackupThatTakesItsPlaceLetsAnOldOneGo() async throws {
        await folder.setNewUpload(.uploaded)
        _ = await runner.run(.changes, now: Self.start)
        let first = try #require(memory.last?.fileName)
        await folder.setNewUpload(.waiting)
        try addWeight()
        _ = await runner.run(.changes, now: time(hours: 1))
        await folder.setNewUpload(.uploaded)
        try removeAWeight()
        try removeAWeight()
        _ = await runner.run(.changes, now: time(hours: 2))
        await runner.removeOldFiles()
        #expect(await folder.names.count == 3)

        await folder.setUpload(.uploaded)
        await runner.removeOldFiles()
        #expect(await folder.removed == [first])
    }

    @Test func aBackupWithMoreInItIsNotReplaced() async throws {
        await folder.setNewUpload(.uploaded)
        _ = await runner.run(.changes, now: Self.start)
        try removeAWeight()
        #expect(await runner.run(.changes, now: time(hours: 1)) == .written)
        await runner.removeOldFiles()
        #expect(await folder.names.count == 2)
    }

    /// The day is the one where the user is: 11:30 and 23:30 are the same, and 00:30 isn't, though in UTC it is.
    @Test(arguments: [(12.0, 1), (13.0, 2)])
    func onlyBackupsOfTheSameLocalDayAreReplaced(hours: Double, left: Int) async throws {
        await folder.setNewUpload(.uploaded)
        _ = await runner.run(.changes, now: Self.start)
        try addWeight()
        _ = await runner.run(.changes, now: time(hours: hours))
        #expect(await folder.names.count == left)
    }

    @Test(arguments: [(BackupKind.finished, BackupKind.changes), (.changes, .finished), (.manual, .changes)])
    func onlyBackupsOfOtherChangesAreReplaced(first: BackupKind, second: BackupKind) async throws {
        await folder.setNewUpload(.uploaded)
        _ = await runner.run(first, now: Self.start)
        try addWeight()
        _ = await runner.run(second, now: time(hours: 1))
        #expect(await folder.names.count == 2)
    }

    @Test(arguments: [false, true])
    func aFailedWriteNeverRemovesAnything(leavesBrokenFile: Bool) async throws {
        try await makeDailyBackups(33, removing: false)
        await folder.forgetCalls()
        try addWeight()
        await folder.fail(.write, with: .phoneFull)
        await folder.leaveBrokenFiles(leavesBrokenFile)
        #expect(await runner.run(.finished, now: time(days: 40)) == .failed)
        #expect(await folder.removed.isEmpty)
    }

    /// A broken file is newer and in iCloud, but it isn't what replaces the good one.
    @Test func aBrokenFileDoesNotReplaceAGoodOne() async throws {
        await folder.setNewUpload(.uploaded)
        _ = await runner.run(.changes, now: Self.start)
        let good = try #require(memory.last?.fileName)
        try addWeight()
        await folder.leaveBrokenFiles(true)
        await folder.fail(.write, with: .phoneFull)
        #expect(await runner.run(.changes, now: time(hours: 1)) == .failed)

        await folder.fail(.write, with: nil)
        await folder.setNewUpload(.waiting)
        #expect(await runner.run(.changes, now: time(hours: 2)) == .written)
        await runner.removeOldFiles()
        #expect(memory.replaceable == [good])
        #expect(await folder.names.count == 3)
    }

    /// The backup that took the place of a good one is broken or was deleted. A newer one with less in it doesn't
    /// make up for that.
    @Test(arguments: [true, false])
    func aGoodBackupStaysWhenTheOneThatReplacedItIsLost(isBroken: Bool) async throws {
        await folder.setNewUpload(.uploaded)
        _ = await runner.run(.changes, now: Self.start)
        let good = try #require(memory.last?.fileName)
        await folder.setNewUpload(.waiting)
        try addWeight()
        _ = await runner.run(.changes, now: time(hours: 1))
        #expect(memory.replaceable == [good])
        let replacement = try #require(memory.last?.fileName)
        if isBroken {
            await folder.damage(replacement)
            #expect(await runner.run(.manual, now: time(hours: 2)) == .failed)
        } else {
            await folder.lose(replacement)
        }

        try removeAWeight()
        try removeAWeight()
        await folder.setUpload(.uploaded)
        await folder.setNewUpload(.uploaded)
        #expect(await runner.run(.changes, now: time(hours: 3)) == .written)
        await runner.removeOldFiles()
        #expect(await folder.names.contains(good))
    }

    /// Files that failed don't count towards the 30, or a month of them would push out every good one.
    @Test func brokenFilesNeverPushOutGoodOnes() async throws {
        try await makeDailyBackups(3)
        let good = await folder.names
        try addWeight()
        await folder.damageFiles(true)
        for day in 3..<35 {
            #expect(await runner.run(.manual, now: time(days: Double(day))) == .failed)
        }
        await folder.damageFiles(false)
        await folder.setNewUpload(.waiting)
        #expect(await runner.run(.changes, now: time(days: 40)) == .written)
        await runner.removeOldFiles()
        #expect(await folder.removed.isEmpty)
        #expect(Array(await folder.names.prefix(3)) == good)
    }

    @Test func aNewInstallationRemovesNoneOfTheFilesItFinds() async throws {
        let foreign = (0..<30).map {
            BackupName(date: time(days: Double($0) - 40), workouts: 1, kind: .finished, install: "0123abcd").fileName
        }
        for name in foreign { await folder.add(name) }
        for number in 0..<100 {
            try addWeight()
            _ = await runner.run(number.isMultiple(of: 3) ? .finished : .changes, now: time(hours: Double(number) * 7))
            await folder.setUpload(.uploaded)
            await runner.removeOldFiles()
        }
        #expect(Array(await folder.names.prefix(30)) == foreign)
        // Its own are thinned out.
        #expect(await folder.names.count == 60)
    }

    @Test func aProblemWithRemovingIsTriedAgainNextTime() async throws {
        try await makeDailyBackups(32, removing: false)
        await folder.fail(.remove, with: .offline)
        await runner.removeOldFiles()
        #expect(memory.problem == nil)
        #expect(await folder.names.count == 32)

        await folder.fail(.remove, with: nil)
        await folder.fail(.files, with: .offline)
        await runner.removeOldFiles()
        #expect(memory.problem == nil)

        await folder.fail(.files, with: nil)
        await runner.removeOldFiles()
        #expect(await folder.names.count == 30)
    }

    // MARK: What is remembered

    @Test func choosingAFolderForgetsWhatWasAboutTheOldOne() async throws {
        _ = await runner.run(.finished, now: Self.start)
        memory.problem = .folderMissing
        memory.failingSince = Self.start
        memory.noFolderSince = Self.start
        memory.replaceable = ["a"]
        memory.untouchedChecksum = "00"
        memory.hasChanges = true
        let install = memory.install

        memory.folderChosen(bookmark: Data([2]), name: "Other")
        #expect(memory.bookmark == Data([2]))
        #expect(memory.folderName == "Other")
        #expect(memory.last == nil)
        #expect(memory.problem == nil)
        #expect(memory.failingSince == nil)
        #expect(memory.waitingSince == nil)
        #expect(memory.noFolderSince == nil)
        #expect(memory.replaceable.isEmpty)
        // These are about the data and the app.
        #expect(memory.untouchedChecksum == "00")
        #expect(memory.hasChanges)
        #expect(memory.install == install)
    }

    @Test func theInstallationKeepsItsMarkUntilItIsRenewed() throws {
        let install = memory.install
        #expect(BackupMemory(defaults: defaults).install == install)
        let name = BackupName(date: Self.start, workouts: 1, kind: .finished, install: install)
        #expect(BackupName(fileName: name.fileName) == name)

        memory.renewInstall()
        #expect(memory.install != install)
        #expect(BackupMemory(defaults: defaults).install == memory.install)
    }

    @Test func storedValuesThatCannotBeReadCountAsAbsent() {
        for key in BackupMemory.Key.allCases {
            #expect(key.rawValue.hasPrefix("backup"))
            defaults.set(Data("nonsense".utf8), forKey: key.rawValue)
        }
        #expect(memory.bookmark == nil)
        #expect(memory.folderName == nil)
        #expect(memory.last == nil)
        #expect(memory.problem == nil)
        #expect(memory.failingSince == nil)
        #expect(memory.replaceable.isEmpty)
        #expect(memory.hasChanges == false)
        #expect(memory.install.count == 8)
        #expect(memory.install == memory.install)
    }
}
