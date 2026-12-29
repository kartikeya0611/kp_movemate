import Foundation
import Testing
@testable import WorkoutCore

struct RestoreFinderTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 820_130_400)
    private static let cannotBeRead = "This backup can't be read."

    private let folder = MemoryBackupFolder()

    private func day(_ number: Int) -> Date { Self.start.addingTimeInterval(Double(number) * 86_400) }

    /// Puts a good backup there, made on that day.
    @discardableResult
    private func add(
        day number: Int, workouts: Int = 4, named name: String? = nil, _ change: (inout Data) -> Void = { _ in }
    ) async throws -> String {
        let file = try makeBackupFile(makeBackupData(workouts: workouts), at: day(number))
        var bytes = file.bytes
        change(&bytes)
        await folder.add(name ?? file.name, bytes: bytes)
        return name ?? file.name
    }

    private func damage(_ bytes: inout Data) { bytes.removeLast(20) }

    private func makeNewer(_ bytes: inout Data) {
        bytes = Data(String(decoding: bytes, as: UTF8.self).replacing(#""version":1"#, with: #""version":2"#).utf8)
    }

    private var read: [String] {
        get async { await folder.calls.compactMap { if case .read(let name) = $0 { name } else { nil } } }
    }

    // MARK: Which one

    @Test func theNewestIsFoundAndNoOtherIsRead() async throws {
        try await add(day: 1)
        let newest = try await add(day: 3)
        try await add(day: 2)

        let found = try await RestoreFinder.find(in: folder)
        let candidate = try #require(found.candidate)
        #expect(candidate.fileName == newest)
        #expect(candidate.header.createdAt == day(3))
        #expect(candidate.data == makeFinishedBackupData())
        #expect(candidate.checksum == candidate.header.checksum)
        #expect(candidate.lastWorkout == .init(title: "Arms", date: Date(timeIntervalSinceReferenceDate: 800_086_400)))
        #expect(candidate.skipped.isEmpty)
        #expect(candidate.fullerDate == nil)
        #expect(await read == [newest])
    }

    @Test func theListIsNewestFirstAndHoldsNoOtherNames() throws {
        let names = [2, 3, 1].map {
            BackupName(date: day($0), workouts: 4, kind: .changes, install: "0123abcd")
        }
        let files = (names.map(\.fileName) + ["Holiday.json", names[0].fileName.replacing(".json", with: " 2.json")])
            .map { StoredFile(fileName: $0, upload: .uploaded) }
        #expect(RestoreFinder.backups(in: files) == [names[1], names[0], names[2]])
    }

    @Test func newerOnesThatCannotBeUsedAreSkippedWithTheirReason() async throws {
        let good = try await add(day: 1)
        try await add(day: 2, damage)
        try await add(day: 3, makeNewer)
        try await add(day: 0)

        let found = try await RestoreFinder.find(in: folder)
        #expect(found.candidate?.fileName == good)
        let expected = [
            SkippedBackup(
                date: day(3), message: "This backup was made by a newer version of the app. Update the app first."),
            SkippedBackup(date: day(2), message: "This backup is damaged."),
        ]
        #expect(found.candidate?.skipped == expected)
        #expect(found.skipped == expected)
        #expect(await read.count == 3)
    }

    /// The file is whole, but its unfinished workout would not come back.
    @Test func aBackupThatCannotBeProvedIsSkipped() async throws {
        let file = try makeBackupFile(makeBackupData(), at: day(1))
        await folder.add(file.name, bytes: file.bytes)
        let found = try await RestoreFinder.find(in: folder)
        #expect(found.candidate == nil)
        #expect(found.skipped == [SkippedBackup(date: day(1), message: Self.cannotBeRead)])
    }

    @Test func noneUsable() async throws {
        #expect(try await RestoreFinder.find(in: folder).candidate == nil)
        #expect(try await RestoreFinder.find(in: folder).skipped.isEmpty)

        try await add(day: 1, damage)
        try await add(day: 2) { $0 = Data("{}".utf8) }
        let found = try await RestoreFinder.find(in: folder)
        #expect(found.candidate == nil)
        #expect(found.skipped == [
            SkippedBackup(date: day(2), message: "This isn't a backup from this app."),
            SkippedBackup(date: day(1), message: "This backup is damaged."),
        ])
    }

    @Test func anOlderOneWithMoreWorkoutsIsNamed() async throws {
        try await add(day: 1, workouts: 3)
        try await add(day: 2, workouts: 4)
        try await add(day: 3, workouts: 4)
        try await add(day: 4, workouts: 3)
        try await add(day: 5, workouts: 2)
        #expect(try await RestoreFinder.find(in: folder).candidate?.fullerDate == day(3))
        #expect(await read.count == 1)
    }

    @Test func oneNewerWithMoreWorkoutsIsNotAnOlderOne() async throws {
        let chosen = try await add(day: 1, workouts: 2)
        try await add(day: 2, workouts: 4)
        let candidate = try await RestoreFinder.find(chosen, in: folder).candidate
        #expect(candidate?.fileName == chosen)
        #expect(candidate?.fullerDate == nil)
        #expect(await read == [chosen])
    }

    @Test func aChosenOneThatCannotBeUsedIsNotSwappedForAnother() async throws {
        try await add(day: 1)
        let chosen = try await add(day: 2, damage)
        let found = try await RestoreFinder.find(chosen, in: folder)
        #expect(found.candidate == nil)
        #expect(found.skipped == [SkippedBackup(date: day(2), message: "This backup is damaged.")])
        #expect(await read == [chosen])
    }

    // MARK: Other names

    /// Review Focus 5. The newest is told by what is inside.
    @Test func renamedBackupsAreFoundWhenNoOtherIsThere() async throws {
        try await add(day: 1, named: "z.json")
        try await add(day: 3, named: "Before the holiday.json")
        try await add(day: 2, named: "copy 2.json", damage)
        await folder.add("shopping.json", bytes: Data("[]".utf8))
        await folder.add("notes.txt", bytes: Data())

        let candidate = try #require(try await RestoreFinder.find(in: folder).candidate)
        #expect(candidate.fileName == "Before the holiday.json")
        // It may be a newer one, but the shopping list isn't a backup at all.
        #expect(candidate.skipped == [SkippedBackup(date: nil, message: "This backup is damaged.")])
        #expect(await read.contains("notes.txt") == false)
    }

    @Test func otherNamesAreLeftAloneWhenABackupIsThere() async throws {
        try await add(day: 5, named: "Before the holiday.json")
        let named = try await add(day: 1)
        #expect(try await RestoreFinder.find(in: folder).candidate?.fileName == named)
        #expect(await read == [named])
    }

    @Test func aRenamedBackupIsFoundWhenEveryOtherIsDamaged() async throws {
        try await add(day: 4, damage)
        // Its name says that it has more workouts in it, but it can't be used either.
        try await add(day: 1, workouts: 4, damage)
        try await add(day: 2, workouts: 3, named: "older.json")
        try await add(day: 3, workouts: 3, named: "newer.json")
        await folder.add("shopping.json", bytes: Data("[]".utf8))

        let found = try await RestoreFinder.find(in: folder)
        #expect(found.candidate?.fileName == "newer.json")
        #expect(found.candidate?.fullerDate == nil)
        let damaged = [4, 1].map { SkippedBackup(date: day($0), message: "This backup is damaged.") }
        #expect(found.skipped == damaged)

        // One that was asked for by name isn't swapped.
        let chosen = try #require(await folder.names.first)
        #expect(try await RestoreFinder.find(chosen, in: folder).candidate == nil)
        // When there is no good one at all, other apps' files aren't worth a word.
        await folder.lose("older.json")
        await folder.lose("newer.json")
        let none = try await RestoreFinder.find(in: folder)
        #expect(none.candidate == nil)
        #expect(none.skipped == damaged)
    }

    @Test func onlyFilesOfOtherAppsAreThere() async throws {
        await folder.add("shopping.json", bytes: Data("[]".utf8))
        let found = try await RestoreFinder.find(in: folder)
        #expect(found.candidate == nil)
        #expect(found.skipped == [SkippedBackup(date: nil, message: "This isn't a backup from this app.")])
    }

    // MARK: Problems

    @Test(arguments: [BackupProblem.offline, .folderMissing, .accessWithdrawn], [true, false])
    func aProblemThatIsNotTheFilesIsThrown(problem: BackupProblem, named: Bool) async throws {
        try await add(day: 1, named: named ? nil : "renamed.json")
        await folder.fail(.read, with: problem)
        await #expect(throws: problem) { try await RestoreFinder.find(in: folder) }

        await folder.fail(.read, with: nil)
        await folder.fail(.files, with: problem)
        await #expect(throws: problem) { try await RestoreFinder.find(in: folder) }
    }

    @Test func aFileThatCannotBeReadIsSkipped() async throws {
        try await add(day: 1)
        await folder.fail(.read, with: .other("NSCocoaErrorDomain 256"))
        let found = try await RestoreFinder.find(in: folder)
        #expect(found.candidate == nil)
        #expect(found.skipped == [SkippedBackup(date: day(1), message: Self.cannotBeRead, mayWorkLater: true)])
    }

    /// The real folder ends a cancelled call with an error like any other. That says nothing about the file.
    /// With one file there is no next one, before which it would be noticed too.
    @Test(arguments: [(MemoryBackupFolder.Step.files, 1), (.read, 1), (.read, 2)], [true, false])
    func aCancelledSearchStopsAtOnceAndBlamesNoFile(
        at place: (step: MemoryBackupFolder.Step, files: Int), named: Bool
    ) async throws {
        let step = place.step
        for number in 1...place.files { try await add(day: number, named: named ? nil : "\(number).json") }
        await folder.hold(step)
        let search = Task { try await RestoreFinder.find(in: folder) }
        await folder.arrival(of: step)
        search.cancel()

        await #expect(throws: BackupProblem.cancelled) { try await search.value }
        #expect(await read.count == (step == .read ? 1 : 0))
    }
}
