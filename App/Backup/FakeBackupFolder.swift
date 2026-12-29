#if DEBUG
import Foundation
import SwiftData
import WorkoutCore

/// A backup folder inside the app for UI tests. Everything written to it is in iCloud at once.
actor FakeBackupFolder: BackupFolder {
    /// `-uiTestBackup`: no folder is chosen yet. `-uiTestBackupStopped`: one is, but it can't be found since 4 days.
    /// `-uiTestBackupRefused`: no folder is chosen yet, and only the first choice is taken.
    /// `-uiTestWelcome`: the folder holds three made-up backups, the newest of them damaged. The app asks whether to
    /// restore or start new, which it does in no other UI test. With `-uiTestSilentFolder` too, the folder never answers.
    enum Kind: String {
        case empty = "-uiTestBackup"
        case missing = "-uiTestBackupStopped"
        case refusing = "-uiTestBackupRefused"
        case withBackups = "-uiTestWelcome"
        case silent = "-uiTestSilentFolder"

        /// What the UI test asks for, if it is about backups.
        init?(arguments: [String]) {
            let kinds: [Kind] = [.silent, .withBackups, .missing, .refusing, .empty]
            guard let kind = kinds.first(where: { arguments.contains($0.rawValue) }) else { return nil }
            self = kind
        }
    }

    private static let choice = (bookmark: Data("made-up".utf8), name: "Workout Backups", isInICloudDrive: true)

    private let kind: Kind
    private var isMissing: Bool
    private var isChosen = false
    private var stored: [String: Data] = [:]

    init(_ kind: Kind) {
        self.kind = kind
        isMissing = kind == .missing
    }

    /// Writes down what the app would remember. Call it before the controller is made.
    @MainActor
    static func prepare(_ kind: Kind, _ memory: BackupMemory) {
        guard kind == .missing else { return }
        let since = Date.now.addingTimeInterval(-4 * 86_400)
        memory.folderChosen(bookmark: choice.bookmark, name: choice.name)
        memory.last = LastBackup(
            fileName: "made-up.json", date: since, checksum: "made-up",
            counts: BackupCounts(workouts: 1, planDays: 5, bodyMetrics: 1), kind: .finished, upload: .uploaded)
        memory.problem = .folderMissing
        memory.failingSince = since
    }

    /// The user picks the folder. A missing one is found again.
    func choose() async throws(BackupProblem) -> BackupController.FolderChoice {
        if kind == .silent {
            // A task of its own, so that cancelling the look doesn't end the waiting, as with the real folder.
            await Task { try? await Task.sleep(for: .seconds(3600)) }.value
        }
        if kind == .refusing, isChosen { throw .other("Refused") }
        isChosen = true
        isMissing = false
        if kind == .withBackups, stored.isEmpty {
            do {
                stored = try await Self.makeBackups()
            } catch {
                throw .other("The made-up backups failed")
            }
        }
        return Self.choice
    }

    // MARK: BackupFolder

    func files() async throws(BackupProblem) -> [StoredFile] {
        guard !isMissing else { throw .folderMissing }
        return stored.keys.sorted().map { StoredFile(fileName: $0, upload: .uploaded) }
    }

    func write(_ bytes: Data, as fileName: String) async throws(BackupProblem) {
        guard !isMissing else { throw .folderMissing }
        guard stored[fileName] == nil else { throw .other("The file is there already") }
        stored[fileName] = bytes
    }

    func read(_ fileName: String) async throws(BackupProblem) -> Data {
        guard !isMissing else { throw .folderMissing }
        guard let bytes = stored[fileName] else { throw .other("No such file") }
        return bytes
    }

    func remove(_ fileName: String) async throws(BackupProblem) {
        guard !isMissing else { throw .folderMissing }
        stored[fileName] = nil
    }

    // MARK: Made-up backups

    /// Three backups of a made-up store, made by the code that makes the real ones: one of 5 days ago with only the
    /// bundled plan, one of 3 days ago with a workout and a body weight too, and one of yesterday with a second workout,
    /// which is cut off at its end.
    @MainActor
    private static func makeBackups() async throws -> [String: Data] {
        let container = try WorkoutStore.makeContainer(inMemory: true)
        let context = container.mainContext
        guard let defaults = UserDefaults(suiteName: UUID().uuidString),
              let plan = Bundle.main.url(forResource: "plan", withExtension: "json")
        else { throw CocoaError(.fileNoSuchFile) }
        try PlanImporter.seedIfEmpty(context: context, planData: Data(contentsOf: plan))

        let folder = FakeBackupFolder(.empty)
        let runner = BackupRunner(container: container, memory: BackupMemory(defaults: defaults), appVersion: "0.1.0")
        runner.folder = folder

        guard await runner.run(.manual, now: Date.now.addingTimeInterval(-5 * 86_400)) == .written else {
            throw CocoaError(.fileWriteUnknown)
        }
        let threeDaysAgo = Date.now.addingTimeInterval(-3 * 86_400)
        context.insert(BodyMetric(measuredAt: threeDaysAgo, weightKg: 70.5, waistCm: 80))
        try addWorkout("Push", at: threeDaysAgo, in: context)
        guard await runner.run(.finished, now: threeDaysAgo.addingTimeInterval(3600)) == .written else {
            throw CocoaError(.fileWriteUnknown)
        }
        let good = await folder.stored

        let yesterday = Date.now.addingTimeInterval(-86_400)
        try addWorkout("Pull", at: yesterday, in: context)
        guard await runner.run(.finished, now: yesterday.addingTimeInterval(3600)) == .written else {
            throw CocoaError(.fileWriteUnknown)
        }
        return await folder.stored.reduce(into: [:]) { files, file in
            files[file.key] = good[file.key] ?? Data(file.value.dropLast(100))
        }
    }

    @MainActor
    private static func addWorkout(_ title: String, at start: Date, in context: ModelContext) throws {
        let workout = Workout(planDay: nil, title: title, startedAt: start, source: .app)
        context.insert(workout)
        let exercises = try context.fetch(FetchDescriptor<Exercise>(sortBy: [SortDescriptor(\.name)]))
        guard let exercise = exercises.first(where: { $0.kind == .strength }) else { throw CocoaError(.fileNoSuchFile) }
        _ = try WorkoutSession.addExercise(exercise, to: workout, completedAt: start, in: context)
        for set in workout.sets {
            set.weightKg = 40
            set.reps = 10
        }
        try WorkoutSession.finish(workout, at: start.addingTimeInterval(1800), in: context)
    }
}
#endif
