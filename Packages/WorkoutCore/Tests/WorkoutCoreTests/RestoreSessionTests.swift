import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct RestoreSessionTests {
    private static let now = Date(timeIntervalSinceReferenceDate: 820_130_400)

    /// The app as it is after a launch: a store, the settings, and what works with them.
    @MainActor
    private struct App {
        let context: ModelContext
        let defaults: InMemoryDefaults
        var memory: BackupMemory { BackupMemory(defaults: defaults) }
        var muse: MuseMemory { MuseMemory(defaults: defaults) }
        var session: RestoreSession { RestoreSession(context: context, memory: memory, defaults: defaults) }

        init(context: ModelContext? = nil, defaults: InMemoryDefaults = InMemoryDefaults()) throws {
            self.context = try context ?? makeContext()
            self.defaults = defaults
        }

        /// What is saved, without unfinished workouts.
        var data: BackupData {
            get throws { try BackupReader.readAll(in: ModelContext(context.container)) }
        }

        func setUp() throws {
            try LaunchSetup.seedPlanIfNeeded(context: context, defaults: defaults, planData: seedPlanData())
            try LaunchSetup.loadHistoryIfNeeded(
                context: context, defaults: defaults, historyData: Data(RestoreSessionTests.bundledHistory.utf8))
            try session.setupFinished()
        }

        func startNew() throws {
            try session.startNew()
            try setUp()
        }

        func restore(_ candidate: RestoreCandidate, inICloudDrive: Bool = true) async throws {
            try await session.restore(
                candidate, bookmark: inICloudDrive ? Data([7]) : nil, folderName: inICloudDrive ? "Backups" : nil,
                now: RestoreSessionTests.now)
        }

        func addWeight() throws {
            context.insert(BodyMetric(measuredAt: RestoreSessionTests.now, weightKg: 71))
            try context.save()
        }
    }

    private static let bundledHistory = #"""
    {"version":1,"workouts":[
      {"date":"2026-03-02","title":"Test Pull","planDay":null,"durationMin":50,"source":"movemate","sets":[
        {"exercise":"Lat Pulldown","setIndex":0,"weightKg":11,"reps":7}]}]}
    """#

    /// The newest backup of a folder that holds only this data.
    private func candidate(_ data: BackupData = makeFinishedBackupData()) async throws -> RestoreCandidate {
        let file = try makeBackupFile(data, at: Self.now.addingTimeInterval(-86_400))
        let folder = MemoryBackupFolder()
        await folder.add(file.name, bytes: file.bytes)
        return try #require(try await RestoreFinder.find(in: folder).candidate)
    }

    private func otherData() -> BackupData {
        var data = makeBackupData(workouts: 2)
        data.planDays[0].name = "Renamed"
        data.bodyMetrics = []
        return data
    }

    /// The starter data, once: nothing twice and nothing left from before.
    private func expectStarterData(_ app: App, _ comment: Comment? = nil) throws {
        let data = try app.data
        #expect(data.planDays.count == 5, comment)
        #expect(Set(data.planDays.map(\.name)).count == 5, comment)
        #expect(data.workouts.map(\.title) == ["Test Pull"], comment)
        #expect(data.bodyMetrics.isEmpty, comment)
        #expect(app.memory.restoreIsUnfinished == false, comment)
        #expect(try app.session.settleAtLaunch(now: Self.now) == .ready, comment)
        #expect(try app.session.canStillRestore(), comment)
    }

    /// Everything of the backup is there, nothing else, and nothing is left to do.
    private func expectRestored(
        _ app: App, _ candidate: RestoreCandidate, inICloudDrive: Bool = true, _ comment: Comment? = nil
    ) throws {
        #expect(try app.data == candidate.data.sorted(), comment)
        let memory = app.memory
        #expect(memory.restoreIsUnfinished == false, comment)
        #expect(memory.last == LastBackup(
            fileName: candidate.fileName, date: candidate.header.createdAt, checksum: candidate.checksum,
            counts: candidate.header.counts, kind: .finished, upload: .unknown), comment)
        #expect(memory.bookmark == (inICloudDrive ? Data([7]) : nil), comment)
        #expect(memory.folderName == (inICloudDrive ? "Backups" : nil), comment)
        #expect((memory.noFolderSince != nil) == !inICloudDrive, comment)
        #expect(memory.hasChanges == false, comment)
        #expect(memory.isRequested == false, comment)
        #expect(memory.finishedCount == candidate.header.counts.workouts, comment)
        #expect(memory.startIsChosen, comment)

        // The app goes on as at every launch, and adds nothing.
        #expect(try app.session.settleAtLaunch(now: Self.now) == .ready, comment)
        try app.setUp()
        #expect(try app.data == candidate.data.sorted(), comment)
        #expect(try app.session.canStillRestore(), comment)
    }

    // MARK: Who sees Welcome

    @Test func aNewAppAsks() throws {
        let app = try App()
        #expect(try app.session.settleAtLaunch(now: Self.now) == .welcome)
        #expect(try app.session.settleAtLaunch(now: Self.now) == .welcome)
    }

    /// Whoever uses the app already is never asked, and nothing of theirs counts as untouched.
    @Test(arguments: [true, false])
    func anExistingUserIsNeverAsked(hasData: Bool) throws {
        let app = try App()
        app.defaults.set(true, forKey: LaunchSetup.planSeededKey)
        if hasData { try BackupRestorer.replaceAll(in: app.context, with: makeFinishedBackupData()) }
        let before = try app.data
        var writes = 0
        app.defaults.onWrite = { writes += 1 }

        #expect(try app.session.settleAtLaunch(now: Self.now) == .ready)
        try app.session.setupFinished()
        #expect(try app.session.canStillRestore() == false)
        #expect(writes == 0)
        #expect(try app.data == before)
    }

    /// From before the app noted that its plan was loaded, or with settings that were lost.
    @Test func anyRowMeansTheAppIsInUse() throws {
        let rows: [@MainActor (ModelContext) -> Void] = [
            { $0.insert(PlanDay(name: "A", sortOrder: 1, notes: nil)) },
            { _ = makeExercise("A", in: $0) },
            { $0.insert(BodyMetric(measuredAt: Self.now, weightKg: 70)) },
            { $0.insert(Workout(planDay: nil, title: "A", startedAt: Self.now, source: .app)) },
            { $0.insert(WorkoutSet(exercise: nil, setIndex: 0, setType: .normal)) },
            {
                $0.insert(PlanExercise(
                    exercise: nil, sortOrder: 0, targetSets: 1, repRangeLow: nil, repRangeHigh: nil, restSeconds: 0,
                    notes: ""))
            },
            {
                $0.insert(WorkoutExercise(
                    exercise: nil, sortOrder: 0, targetSets: 1, repRangeLow: nil, repRangeHigh: nil, restSeconds: 0,
                    notes: ""))
            },
        ]
        #expect(rows.count == WorkoutSchema.models.count)
        for row in rows {
            let app = try App()
            row(app.context)
            try app.context.save()
            #expect(try app.session.settleAtLaunch(now: Self.now) == .ready)
        }
    }

    /// The phone lost power within seconds of a restore: the store was saved, but the settings weren't. The starter data
    /// must not be added, also when the backup has no plan, and also when the app is closed again at any moment.
    @Test(arguments: [true, false])
    func restoredDataIsNotMixedWithStarterDataWhenTheSettingsAreLost(hasPlan: Bool) async throws {
        var data = makeFinishedBackupData()
        if !hasPlan {
            data.planDays = []
            data.planExercises = []
            for index in data.workouts.indices { data.workouts[index].planDay = nil }
        }
        let app = try App()
        try BackupRestorer.replaceAll(in: app.context, with: data)
        let moments = try await moments(of: app) { _ = try app.session.settleAtLaunch(now: Self.now) }
        #expect(moments.count > 1)
        for restarted in try [app] + moments.map({ try $0.restart() }) {
            #expect(try restarted.session.settleAtLaunch(now: Self.now) == .ready)
            try restarted.setUp()
            #expect(try restarted.data == data.sorted())
            #expect(try restarted.session.canStillRestore() == false)
        }
    }

    // MARK: Start new

    @Test func startNewLoadsTheStarterDataOnce() throws {
        let app = try App()
        try app.startNew()
        try expectStarterData(app)
        // The next launch.
        try app.setUp()
        try expectStarterData(app)

        try app.addWeight()
        #expect(try app.session.canStillRestore() == false)
        // Setup runs at every launch, and must never take what is the user's for untouched.
        try app.setUp()
        #expect(try app.session.canStillRestore() == false)
    }

    @Test func closedBeforeTheStarterDataIsLoaded() throws {
        let app = try App()
        try app.session.startNew()
        #expect(try app.session.settleAtLaunch(now: Self.now) == .ready)
        try app.setUp()
        try expectStarterData(app)
    }

    /// Only a restore that didn't finish leaves data that may be thrown away. Anything else would be mixed with the
    /// starter data, or lost.
    @Test func startNewIsRefusedOverDataThatMayBeTheUsers() async throws {
        let app = try App()
        let candidate = try await candidate()
        try await app.restore(candidate)
        var writes = 0
        app.defaults.onWrite = { writes += 1 }

        #expect(throws: RestoreError.storeIsInUse) { try app.session.startNew() }
        #expect(writes == 0)
        try expectRestored(app, candidate)
    }

    /// A backup was asked for, and failed, before the restore that didn't finish. That was about data that is gone, so
    /// the starter data mustn't become the newest backup because of it.
    @Test func startNewOwesNoBackupAndHasNoProblem() async throws {
        let app = try await app(.starterData)
        let memory = app.memory
        memory.folderChosen(bookmark: Data([7]), name: "Backups")
        memory.requestBackup()
        memory.problem = .phoneFull
        memory.runProblem = .phoneFull
        memory.failingSince = Self.now
        memory.restore = try record(of: try await candidate())
        try app.startNew()

        #expect(memory.problem == nil)
        #expect(memory.runProblem == nil)
        #expect(memory.failingSince == nil)
        #expect(memory.folderName == "Backups")
        let folder = MemoryBackupFolder()
        let runner = BackupRunner(container: app.context.container, memory: memory, appVersion: "0.1.0")
        runner.folder = folder
        #expect(await runner.run(.changes, now: Self.now) == .upToDate)
        #expect(await folder.names.isEmpty)
    }

    /// An unfinished workout is in no backup, so the data looks untouched, but it would be lost.
    @Test func anUnfinishedWorkoutIsNotLostByRestoring() throws {
        let app = try App()
        try app.startNew()
        let exercise = try #require(try app.context.fetch(FetchDescriptor<Exercise>()).first)
        logWorkout(app.context, exercise: exercise, startedAt: Self.now, sets: [], finished: false)
        try app.context.save()
        #expect(try app.session.canStillRestore() == false)
    }

    // MARK: Restoring

    @Test(arguments: [true, false])
    func restoreIntoNewApp(inICloudDrive: Bool) async throws {
        let candidate = try await candidate()
        let old = try App()
        try BackupRestorer.replaceAll(in: old.context, with: candidate.data)
        let checklist = try await MuseExporter(modelContainer: old.context.container).checklist()

        let app = try App()
        #expect(try app.session.settleAtLaunch(now: Self.now) == .welcome)
        try await app.restore(candidate, inICloudDrive: inICloudDrive)

        try expectRestored(app, candidate, inICloudDrive: inICloudDrive)
        // The inbox recognises every workout.
        let restored = try await MuseExporter(modelContainer: app.context.container).checklist()
        #expect(restored == checklist)
        #expect(restored.workouts.count == 4)
    }

    /// What is remembered about the data that was there fits nothing any more.
    @Test func whatBelongedToTheOldDataIsForgotten() async throws {
        let app = try App()
        try app.startNew()
        ImportUndo.record(
            ImportReceipt(workoutIDs: [backupID(401)], createdExerciseIDs: [], summary: "1 workout added"),
            at: Self.now, defaults: app.defaults)
        let rest = RestTimer(setID: backupID(601), startedAt: .now, seconds: 90, nextLabel: "Set 2")
        app.defaults.set(try JSONEncoder().encode(rest), forKey: RestController.storageKey)
        var watch = PhoneSync.Record()
        watch.rest = rest
        watch.changes = [backupID(601): .init()]
        watch.info = WorkoutSnapshot.Info(id: backupID(401), title: "Old", planDayID: nil, startedAt: Self.now, exercises: [])
        watch.closedWorkouts = [ClosedWorkout(info: try #require(watch.info), closedAt: Self.now, ending: .finished)]
        watch.revision = 41
        watch.appliedCommandIDs = [backupID(9)]
        app.defaults.set(try JSONEncoder().encode(watch), forKey: PhoneSync.storageKey)

        let muse = app.muse
        let picture = try PlanPicture.take(in: app.context)
        muse.lastUpdate = MusePlanUpdate(
            receivedAt: Self.now, receipts: ["a"], addedDays: [], changedDays: [], unchangedDays: [], libraryLines: [],
            before: picture, after: picture)
        muse.unfinishedUpdate = MuseStep(planBefore: picture, needsPictureAfter: false, record: muse.record)
        muse.removalQuestion = RemovalQuestion(days: ["Pull"], receipt: "b", isWholePlan: true, receivedAt: Self.now)
        muse.problem = PlanProblem(receivedAt: Self.now, reason: "No", planWasChanged: false)
        muse.batchHasChangedPlan = true
        muse.lastSentFingerprint = "f"
        muse.handledReceipts = ["a", "b"]
        muse.unreported = [PlanResult(receipt: "a", status: .applied)]
        muse.wasConnected = true
        muse.isOn = true
        muse.lastSentAt = Self.now
        let install = app.memory.install

        try await app.restore(try await candidate())

        #expect(ImportUndo.load(defaults: app.defaults) == nil)
        #expect(app.defaults.data(forKey: RestController.storageKey) == nil)
        #expect(muse.lastUpdate == nil)
        #expect(muse.unfinishedUpdate == nil)
        #expect(muse.removalQuestion == nil)
        #expect(muse.problem == nil)
        #expect(muse.batchHasChangedPlan == false)
        #expect(muse.lastSentFingerprint == nil)
        #expect(app.memory.install != install)
        // These are about the inbox and the Watch, and stay.
        #expect(muse.handledReceipts == ["a", "b"])
        #expect(muse.unreported.count == 1)
        #expect(muse.wasConnected && muse.isOn)
        #expect(muse.lastSentAt == Self.now)
        let sync = PhoneSync(context: app.context, rest: FakeRest(), defaults: app.defaults)
        #expect(sync.record.info == nil)
        #expect(sync.record.rest == nil)
        #expect(sync.record.changes.isEmpty)
        #expect(sync.record.closedWorkouts.isEmpty)
        #expect(sync.record.revision == 41)
        #expect(sync.record.appliedCommandIDs == [backupID(9)])
    }

    /// Settings as they are with a rest and a walk running, and an ended one of each.
    private func saveCountdowns(in defaults: InMemoryDefaults) throws {
        let rest = RestTimer(setID: backupID(601), startedAt: .now, seconds: 90, nextLabel: "Set 2")
        let walk = CardioCountdown(setID: backupID(602), startedAt: .now, minutes: 15, exerciseName: "Treadmill Walk")
        let ended = CardioCountdown(setID: backupID(603), startedAt: .distantPast, minutes: 10, exerciseName: "Bike")
        for key in ["restTimer", "endedRest"] { defaults.set(try JSONEncoder().encode(rest), forKey: key) }
        defaults.set(try JSONEncoder().encode(walk), forKey: "cardioCountdown")
        defaults.set(try JSONEncoder().encode([ended]), forKey: "endedCardio")
    }

    /// The next launch finds no rest and no walk, so it announces and shows none.
    private func expectNoCountdown(_ defaults: InMemoryDefaults) {
        for key in ["restTimer", "endedRest", "cardioCountdown", "endedCardio"] {
            #expect(defaults.data(forKey: key) == nil, "\(key) is still saved")
        }
        let rest = RestController(defaults: defaults, notifications: FakeNotifications())
        rest.restore()
        #expect(rest.latest == nil)
        #expect(rest.phoneAnnouncesAt == nil)
        let cardio = CardioController(defaults: defaults, notifications: FakeNotifications(), rest: rest)
        cardio.restore(at: .now)
        #expect(cardio.unticked.isEmpty)
        #expect(cardio.phoneAnnouncesAt == nil)
    }

    @Test func noCountdownOutlivesARestore() async throws {
        let app = try App()
        try app.startNew()
        try saveCountdowns(in: app.defaults)

        try await app.restore(try await candidate())

        expectNoCountdown(app.defaults)
    }

    /// The app was closed right after the store was replaced, and the next launch completes the restore.
    @Test func noCountdownOutlivesARestoreSettledAtLaunch() async throws {
        let candidate = try await candidate()
        let app = try App()
        try app.startNew()
        try saveCountdowns(in: app.defaults)
        app.memory.restore = try record(of: candidate)
        try BackupRestorer.replaceAll(in: app.context, with: candidate.data)

        #expect(try app.session.settleAtLaunch(now: Self.now) == .ready)

        expectNoCountdown(app.defaults)
    }

    @Test func noCountdownOutlivesStartingNewAfterACutOffRestore() async throws {
        let app = try await app(.cutOffRestore)
        try saveCountdowns(in: app.defaults)

        try app.startNew()

        expectNoCountdown(app.defaults)
    }

    /// A `PhoneSync` that is in use holds a copy, which must not bring the old workouts back.
    @Test func thePhonesSideOfTheWatchForgetsItsWorkoutsInMemoryToo() throws {
        let app = try App()
        try BackupRestorer.replaceAll(in: app.context, with: makeBackupData())
        let sync = PhoneSync(context: app.context, rest: FakeRest(), defaults: app.defaults)
        #expect(try sync.storeChanged(now: Self.now)?.workout?.title == "Older")
        let revision = sync.record.revision

        try BackupRestorer.removeAll(in: app.context)
        sync.forgetWorkouts()
        #expect(sync.record.info == nil)
        #expect(sync.record.revision == revision)
        let later = PhoneSync(context: app.context, rest: FakeRest(), defaults: app.defaults)
        #expect(later.record.info == nil)
        #expect(later.record.revision == revision)

        // The Watch takes the next one for newer, and no old workout comes back in it.
        let snapshot = try sync.currentSnapshot(now: Self.now)
        #expect(snapshot.revision > revision)
        #expect(snapshot.workout == nil)
        #expect(sync.record.closedWorkouts.isEmpty)
    }

    @Test func theRestoredDataCountsAsBackedUpAndNoFileIsEverRemoved() async throws {
        let folder = MemoryBackupFolder()
        for day in 0..<33 {
            let file = try makeBackupFile(makeFinishedBackupData(), at: Self.now.addingTimeInterval(Double(day - 40) * 86_400))
            await folder.add(file.name, bytes: file.bytes)
        }
        let app = try App()
        try await app.restore(try #require(try await RestoreFinder.find(in: folder).candidate))
        await folder.forgetCalls()

        let runner = BackupRunner(container: app.context.container, memory: app.memory, appVersion: "0.1.0")
        runner.folder = folder
        #expect(app.memory.hasChanges == false)
        #expect(await runner.run(.changes, now: Self.now) == .upToDate)
        await runner.removeOldFiles()
        try app.addWeight()
        #expect(await runner.run(.changes, now: Self.now) == .written)
        await folder.setUpload(.uploaded)
        await runner.removeOldFiles()
        #expect(await folder.removed.isEmpty)
        #expect(await folder.names.count == 34)
    }

    /// Restored over a backup that was under way: its end must not say anything about the new data.
    @Test(arguments: [true, false])
    func aBackupUnderWayDoesNotOverruleTheRestore(isChangedAfterwards: Bool) async throws {
        let app = try App()
        try app.startNew()
        let memory = app.memory
        memory.folderChosen(bookmark: Data([1]), name: "Old")
        let folder = MemoryBackupFolder()
        let runner = BackupRunner(container: app.context.container, memory: memory, appVersion: "0.1.0")
        runner.folder = folder
        await folder.hold(.write)
        async let outcome = runner.run(.manual, now: Self.now)
        await folder.arrival(of: .write)
        let candidate = try await candidate()
        try await app.restore(candidate)
        // As the app marks it after a save.
        if isChangedAfterwards { memory.hasChanges = true }
        await folder.release(.write)

        #expect(await outcome == .failed)
        #expect(memory.last?.fileName == candidate.fileName)
        #expect(memory.folderName == "Backups")
        #expect(memory.problem == nil)
        #expect(memory.runStartedAt == nil)
        #expect(memory.isRequested == false)
        #expect(memory.hasChanges == isChangedAfterwards)
    }

    /// Another version may have laid the bytes out differently. The file's own checksum is then not the one the store
    /// is compared by.
    @Test func aFileLaidOutDifferentlyIsStillRecognised() async throws {
        let file = try makeBackupFileLaidOutDifferently(makeFinishedBackupData(), at: Self.now.addingTimeInterval(-60))
        let folder = MemoryBackupFolder()
        await folder.add(file.name, bytes: file.bytes)
        let candidate = try #require(try await RestoreFinder.find(in: folder).candidate)
        #expect(candidate.checksum != candidate.header.checksum)
        let app = try App()
        var closed: InMemoryDefaults?
        app.defaults.onWrite = {
            // The record is there, the rest isn't.
            if closed == nil, app.memory.restoreIsUnfinished { closed = app.defaults.copy() }
        }
        try await app.restore(candidate)
        let later = try App(context: ModelContext(app.context.container), defaults: try #require(closed))
        #expect(try later.session.settleAtLaunch(now: Self.now) == .ready)
        try expectRestored(later, candidate)

        // "Back up now" finds the same data in it.
        let runner = BackupRunner(container: later.context.container, memory: later.memory, appVersion: "0.1.0")
        runner.folder = folder
        #expect(await runner.run(.manual, now: Self.now) == .upToDate)
        #expect(later.memory.problem == nil)
    }

    @Test func theWrongBackupCanBePutRight() async throws {
        let (first, second) = (try await candidate(), try await candidate(otherData()))
        let app = try App()
        try await app.restore(first)
        #expect(try app.session.canStillRestore())
        try await app.restore(second)
        try expectRestored(app, second)

        try app.addWeight()
        #expect(try app.session.canStillRestore() == false)
    }

    /// The full look at the store is slow, so the counts must be enough to say no.
    @Test func dataWithOtherCountsIsNotReadToTellThatItIsNew() async throws {
        let app = try App()
        try app.startNew()
        #expect(app.memory.untouchedCounts == BackupCounts(workouts: 1, planDays: 5, bodyMetrics: 0))
        try await app.restore(try await candidate())
        #expect(app.memory.untouchedCounts == BackupCounts(workouts: 4, planDays: 3, bodyMetrics: 3))

        // With a note that matches whatever is in the store, only the counts can say no.
        try app.addWeight()
        app.memory.untouchedChecksum = try BackupFile.checksum(of: try app.data)
        #expect(try app.session.canStillRestore() == false)
        // Notes from before the counts were kept.
        app.memory.untouchedCounts = nil
        #expect(try app.session.canStillRestore())
        // The same counts, but something else in it.
        app.memory.untouchedCounts = try app.data.counts
        #expect(try app.session.canStillRestore())
        let day = try #require(try app.context.fetch(FetchDescriptor<PlanDay>()).first)
        day.name = "Renamed"
        try app.context.save()
        #expect(try app.session.canStillRestore() == false)
    }

    /// The count at every launch must not make a backup of data that nobody has touched.
    @Test(arguments: [true, false])
    func openingTheAppBacksUpNoUntouchedData(isRestored: Bool) async throws {
        let app = try App()
        if isRestored { try await app.restore(try await candidate()) } else { try app.startNew() }
        let folder = MemoryBackupFolder()
        if let last = app.memory.last { await folder.add(last.fileName) }
        // Also when what was noted is wrong.
        for noted in [app.memory.finishedCount, 99] {
            app.memory.finishedCount = noted
            app.memory.lookedAtStore(finishedCount: try app.data.workouts.count)
            let runner = BackupRunner(container: app.context.container, memory: app.memory, appVersion: "0.1.0")
            runner.folder = folder
            #expect(await runner.run(.changes, now: Self.now) == .upToDate)
        }
        #expect(await folder.written.isEmpty)
    }

    // MARK: How a restore ends

    private func outcome(
        of candidate: RestoreCandidate, in app: App, appIsInUse: Bool
    ) async -> RestoreSession.Outcome {
        await app.session.replaceData(
            with: candidate, bookmark: Data([7]), folderName: "Backups", appIsInUse: appIsInUse, now: Self.now)
    }

    @Test(arguments: [true, false])
    func aRestoreThatWorks(appIsInUse: Bool) async throws {
        let app = try App()
        if appIsInUse { try app.startNew() }
        let candidate = try await candidate()
        #expect(await outcome(of: candidate, in: app, appIsInUse: appIsInUse) == .restored)
        try expectRestored(app, candidate)
    }

    /// Saved between choosing "Restore from backup" and "Restore", for example by the Watch.
    @Test func dataThatIsNewByNowIsNeverReplaced() async throws {
        let app = try App()
        try app.startNew()
        try app.addWeight()
        let before = try app.data
        var writes = 0
        app.defaults.onWrite = { writes += 1 }

        #expect(await outcome(of: try await candidate(), in: app, appIsInUse: true) == .dataIsNew)
        #expect(try app.data == before)
        #expect(writes == 0)
        #expect(try app.session.settleAtLaunch(now: Self.now) == .ready)
    }

    /// What is left there isn't the user's, so nothing but Welcome may follow, whatever was open before.
    @Test(arguments: [true, false])
    func aRestoreThatDoesNotFinishLeadsOnlyToWelcome(appIsInUse: Bool) async throws {
        let app = try App()
        if appIsInUse { try app.startNew() }
        #expect(await outcome(of: try await oddCandidate(), in: app, appIsInUse: appIsInUse) == .unfinished)
        #expect(try app.session.settleAtLaunch(now: Self.now) == .welcomeAfterCutOff)

        // From there it can be done again.
        let candidate = try await candidate()
        #expect(await outcome(of: candidate, in: app, appIsInUse: false) == .restored)
        try expectRestored(app, candidate)
    }

    /// Refused before the store is touched. If it wasn't the user's data before, it still isn't.
    @Test(arguments: [true, false])
    func aRestoreThatCannotBeginChangesNothing(earlierWasCutOff: Bool) async throws {
        let app = try await app(earlierWasCutOff ? .cutOffRestore : .starterData)
        let before = try app.data
        let normal = try await candidate()
        var data = normal.data
        data.workouts.append(data.workouts[0])
        let broken = RestoreCandidate(
            fileName: normal.fileName, header: normal.header, data: data, checksum: normal.checksum, skipped: [],
            fullerDate: nil)
        #expect(await outcome(of: broken, in: app, appIsInUse: !earlierWasCutOff)
            == (earlierWasCutOff ? .unfinished : .failed))
        #expect(try app.data == before)
        #expect(app.memory.restoreIsUnfinished == earlierWasCutOff)
    }

    // MARK: Failures

    /// The "save failed … Code=513" lines this prints in the test log are expected.
    @Test func failingSave() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "test.store")
        let candidate = try await candidate()
        try await failRestoring(candidate, over: url)
    }

    private func failRestoring(_ candidate: RestoreCandidate, over url: URL) async throws {
        let writable = try App(context: ModelContext(try WorkoutStore.makeContainer(url: url)))
        try writable.startNew()
        let before = try writable.data
        let app = try App(context: try makeReadOnlyContext(url: url), defaults: writable.defaults.copy())

        await #expect(throws: (any Error).self) { try await app.restore(candidate) }
        #expect(app.memory.restoreIsUnfinished == false)
        #expect(try app.session.canStillRestore())
        #expect(try app.data == before)

        // An earlier restore was cut off, and this one can't begin. It is still known that the data isn't the user's.
        app.memory.restore = try record(of: try await self.candidate(otherData()))
        await #expect(throws: (any Error).self) { try await app.restore(candidate) }
        #expect(try app.session.settleAtLaunch(now: Self.now) == .welcomeAfterCutOff)
        #expect(throws: (any Error).self) { try app.session.startNew() }
        #expect(try app.session.settleAtLaunch(now: Self.now) == .welcomeAfterCutOff)
        #expect(try app.data == before)
    }

    /// Right after a failed save, SwiftData counts no plan days, though they are all there. The plan must not be loaded a
    /// second time because of that. (Here that shows as another failing save.)
    @Test(arguments: [true, false])
    func aFailureIsNotTakenForAnEmptyPlan(whileRestoring: Bool) async throws {
        var data = makeFinishedBackupData()
        data.planDays = []
        data.planExercises = []
        for index in data.workouts.indices { data.workouts[index].planDay = nil }
        let candidate = try await candidate(data)
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try await failThenSetUp(candidate, whileRestoring: whileRestoring, at: folder.appending(path: "test.store"))
    }

    private func failThenSetUp(_ candidate: RestoreCandidate, whileRestoring: Bool, at url: URL) async throws {
        try App(context: ModelContext(try WorkoutStore.makeContainer(url: url))).startNew()
        let app = try App(context: try makeReadOnlyContext(url: url))
        if whileRestoring {
            await #expect(throws: (any Error).self) { try await app.restore(candidate) }
        } else {
            app.memory.restore = try record(of: candidate)
            #expect(throws: (any Error).self) { try app.session.startNew() }
        }
        try LaunchSetup.seedPlanIfNeeded(context: app.context, defaults: app.defaults, planData: seedPlanData())
        #expect(try app.context.fetch(FetchDescriptor<PlanDay>()).count == 5)
    }

    private func record(of candidate: RestoreCandidate) throws -> RestoreRecord {
        RestoreRecord(last: LastBackup(
            fileName: candidate.fileName, date: candidate.header.createdAt, checksum: candidate.checksum,
            counts: candidate.header.counts, kind: .finished, upload: .unknown))
    }

    /// Its unfinished workout is written but never read back, so the store seems to hold something else.
    private func oddCandidate() async throws -> RestoreCandidate {
        let normal = try await candidate()
        return RestoreCandidate(
            fileName: normal.fileName, header: normal.header, data: makeBackupData(),
            checksum: try BackupFile.checksum(of: makeBackupData()), skipped: [], fullerDate: nil)
    }

    @Test func aStoreThatEndsUpDifferentIsNeverTakenForTheUsers() async throws {
        let (normal, odd) = (try await candidate(), try await oddCandidate())
        let app = try App()
        await #expect(throws: RestoreError.notAsInBackup) { try await app.restore(odd) }
        #expect(app.memory.restoreIsUnfinished)
        #expect(app.memory.last == nil)
        #expect(try app.session.settleAtLaunch(now: Self.now) == .welcomeAfterCutOff)

        let restarted = try App(context: app.context, defaults: app.defaults.copy())
        try restarted.startNew()
        try expectStarterData(restarted)
        try await app.restore(normal)
        try expectRestored(app, normal)
    }

    @Test func aRecordThatCannotBeReadIsStillACutOffRestore() throws {
        let app = try App()
        try app.startNew()
        app.defaults.set(Data("nonsense".utf8), forKey: BackupMemory.Key.restore.rawValue)
        #expect(app.memory.restore == nil)
        #expect(try app.session.settleAtLaunch(now: Self.now) == .welcomeAfterCutOff)
        try app.startNew()
        try expectStarterData(app)
    }

    // MARK: Closed at any moment

    /// What was there before.
    enum Before: CaseIterable {
        case nothing, starterData, anotherBackup, cutOffRestore
    }

    /// What is saved at the moment the app is closed.
    private struct Moment {
        let data: BackupData
        let defaults: InMemoryDefaults

        /// Starts the app again from here.
        @MainActor func restart() throws -> App {
            let app = try App(defaults: defaults.copy())
            try BackupRestorer.replaceAll(in: app.context, with: data)
            return app
        }
    }

    @MainActor
    private final class Moments {
        private(set) var all: [Moment] = []
        private var isBefore = true

        /// Call it before and after every write to the settings. The store can only change between two of them, so
        /// a moment that differs in nothing from the last one is left out.
        func note(_ app: App) throws {
            let data = try app.data
            if !isBefore || all.last?.data != data { all.append(Moment(data: data, defaults: app.defaults.copy())) }
            isBefore.toggle()
        }
    }

    private func moments(of app: App, during work: () async throws -> Void) async throws -> [Moment] {
        let moments = Moments()
        var failure: (any Error)?
        app.defaults.onWrite = {
            MainActor.assumeIsolated {
                do { try moments.note(app) } catch { failure = error }
            }
        }
        defer { app.defaults.onWrite = {} }
        try await work()
        if let failure { throw failure }
        return moments.all
    }

    private func app(_ before: Before) async throws -> App {
        let app = try App()
        switch before {
        case .nothing: break
        case .starterData: try app.startNew()
        case .anotherBackup: try await app.restore(try await candidate(otherData()), inICloudDrive: false)
        case .cutOffRestore:
            try app.startNew()
            app.memory.restore = try record(of: try await candidate(otherData()))
        }
        return app
    }

    @Test(arguments: zip(Before.allCases, [true, false, true, false]))
    func cutOff(before: Before, inICloudDrive: Bool) async throws {
        let candidate = try await candidate()
        let app = try await app(before)
        let old = try app.data
        let moments = try await moments(of: app) { try await app.restore(candidate, inICloudDrive: inICloudDrive) }
        try expectRestored(app, candidate, inICloudDrive: inICloudDrive)
        #expect(moments.count > 15)

        var settled = 0
        for (index, moment) in moments.enumerated() {
            let comment = Comment(rawValue: "\(before), moment \(index) of \(moments.count)")
            let restarted = try moment.restart()
            let launch = try restarted.session.settleAtLaunch(now: Self.now)
            if moment.data == candidate.data.sorted() {
                settled += 1
                #expect(launch == .ready, comment)
                try expectRestored(restarted, candidate, inICloudDrive: inICloudDrive, comment)
                continue
            }
            #expect(moment.data == old, comment)
            guard index > 0 || before == .cutOffRestore else {
                // Nothing has begun yet.
                #expect(launch == (before == .nothing ? .welcome : .ready), comment)
                continue
            }
            #expect(launch == .welcomeAfterCutOff, comment)
            try await restarted.restore(candidate, inICloudDrive: inICloudDrive)
            try expectRestored(restarted, candidate, inICloudDrive: inICloudDrive, comment)

            let another = try moment.restart()
            #expect(try another.session.settleAtLaunch(now: Self.now) == .welcomeAfterCutOff, comment)
            try another.startNew()
            try expectStarterData(another, comment)
        }
        #expect(settled > 10)
    }

    /// Closed again and again while the launch finishes the restore.
    @Test func cutOffWhileSettling() async throws {
        let candidate = try await candidate()
        let first = try await app(.starterData)
        let moments = try await moments(of: first) { try await first.restore(candidate) }
        let afterSave = try #require(moments.first { $0.data == candidate.data.sorted() })

        let app = try afterSave.restart()
        let later = try await self.moments(of: app) { _ = try app.session.settleAtLaunch(now: Self.now) }
        #expect(later.count > 10)
        for (index, moment) in later.enumerated() {
            let comment = Comment(rawValue: "moment \(index) of \(later.count)")
            let restarted = try moment.restart()
            #expect(try restarted.session.settleAtLaunch(now: Self.now) == .ready, comment)
            try expectRestored(restarted, candidate, comment)
        }
    }

    /// Start new after a cut-off restore, closed at any moment too: asked again, or the starter data once.
    @Test func cutOffWhileStartingNew() async throws {
        let app = try await app(.cutOffRestore)
        app.memory.last = try record(of: try await candidate()).last
        let moments = try await moments(of: app) { try app.startNew() }
        #expect(moments.count > 5)
        for (index, moment) in moments.enumerated() {
            let comment = Comment(rawValue: "moment \(index) of \(moments.count)")
            let restarted = try moment.restart()
            if try restarted.session.settleAtLaunch(now: Self.now) == .ready {
                try restarted.setUp()
            } else {
                #expect(restarted.memory.restoreIsUnfinished, comment)
                try restarted.startNew()
            }
            try expectStarterData(restarted, comment)
            // No poor backup may become the newest one by itself.
            #expect(restarted.memory.last == nil, comment)
        }
    }

    /// The same with a real file, closed right after the save.
    @Test func whatWasSavedIsRecognisedWhenTheStoreIsOpenedAgain() async throws {
        let candidate = try await candidate()
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "test.store")

        let defaults = InMemoryDefaults()
        do {
            let app = try App(context: ModelContext(try WorkoutStore.makeContainer(url: url)), defaults: defaults)
            try app.startNew()
            app.memory.restore = try record(of: candidate)
            try BackupRestorer.replaceAll(in: app.context, with: candidate.data)
        }
        do {
            let app = try App(context: ModelContext(try WorkoutStore.makeContainer(url: url)), defaults: defaults)
            #expect(try app.session.settleAtLaunch(now: Self.now) == .ready)
            try expectRestored(app, candidate, inICloudDrive: false)
        }
    }
}
