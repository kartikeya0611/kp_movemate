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

    private var storeData: BackupData {
        get throws { try BackupReader.readAll(in: ModelContext(context.container)) }
    }

    private func notice(at now: Date) -> BackupNotice? {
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
        let added = try #require(try context.fetch(
            FetchDescriptor<BodyMetric>(predicate: #Predicate { $0.weightKg == 71 })).first)
        context.delete(added)
        try context.save()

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

    // MARK: Another folder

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
