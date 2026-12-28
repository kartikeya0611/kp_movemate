import Foundation
import Testing
@testable import WorkoutCore

struct BackupRetentionTests {
    private static let exactName = "Workout backup 2026-12-28 14.10.05Z - 48 workouts - finished - 3f9a2c1b.json"
    private static let install = "3f9a2c1b"
    private static let start = Date(timeIntervalSinceReferenceDate: 810_000_000)

    private func name(
        _ number: Int, workouts: Int = 2, kind: BackupKind = .finished, install: String = install
    ) -> String {
        BackupName(
            date: Self.start.addingTimeInterval(Double(number) * 3600), workouts: workouts, kind: kind,
            install: install
        ).fileName
    }

    /// A backup made `number` hours after the first, so a higher number is newer.
    private func file(
        _ number: Int, workouts: Int = 2, kind: BackupKind = .finished, install: String = install,
        upload: UploadState = .uploaded
    ) -> StoredFile {
        StoredFile(fileName: name(number, workouts: workouts, kind: kind, install: install), upload: upload)
    }

    private func removable(
        _ files: [StoredFile], last: String?, replaceable: Set<String> = []
    ) -> [String] {
        BackupRetention.removable(files, install: Self.install, last: last, replaceable: replaceable)
    }

    // MARK: Names

    @Test func nameRoundTrip() throws {
        let name = try #require(BackupName(fileName: Self.exactName))
        #expect(name.date == (try Date("2026-12-28T14:10:05Z", strategy: .iso8601)))
        #expect(name.workouts == 48)
        #expect(name.kind == .finished)
        #expect(name.install == Self.install)
        #expect(name.fileName == Self.exactName)
    }

    @Test(arguments: [BackupKind.finished, .changes, .manual], [0, 1, 48])
    func everyKindAndCountRoundTrips(kind: BackupKind, workouts: Int) {
        let name = BackupName(date: Self.start, workouts: workouts, kind: kind, install: Self.install)
        #expect(name.fileName.contains(" - \(workouts) workouts - \(kind.rawValue) - "))
        #expect(BackupName(fileName: name.fileName) == name)
    }

    @Test(arguments: [-0.75, 0.999_999])
    func aFractionOfASecondIsCutOff(fraction: Double) {
        let name = BackupName(
            date: Self.start.addingTimeInterval(fraction), workouts: 1, kind: .manual, install: Self.install)
        let whole = Self.start.addingTimeInterval(fraction.rounded(.down))
        #expect(BackupName(fileName: name.fileName)?.date == whole)
    }

    @Test(arguments: [
        "My backup.json",
        "",
        exactName.replacing(".json", with: " 2.json"),
        exactName.replacing(".json", with: ""),
        exactName.replacing(".json", with: ".JSON"),
        exactName + " ",
        " " + exactName,
        "." + exactName + ".icloud",
        exactName.replacing("Workout backup", with: "workout backup"),
        exactName.replacing("Workout backup ", with: "Workout backup  "),
        exactName.replacing("2026-12-28", with: "2026-02-30"),
        exactName.replacing("14.10.05Z", with: "24.10.05Z"),
        exactName.replacing("14.10.05Z", with: "14.10.05.5Z"),
        exactName.replacing("14.10.05Z", with: "14:10:05Z"),
        exactName.replacing("48 workouts", with: "1 workout"),
        exactName.replacing("48 workouts", with: "048 workouts"),
        exactName.replacing("48 workouts", with: "+48 workouts"),
        exactName.replacing("48 workouts", with: "-1 workouts"),
        exactName.replacing("48 workouts", with: "workouts"),
        exactName.replacing("finished", with: "Finished"),
        exactName.replacing("finished", with: "automatic"),
        exactName.replacing("3f9a2c1b", with: "3F9A2C1B"),
        exactName.replacing("3f9a2c1b", with: "3f9a2c1"),
        exactName.replacing("3f9a2c1b", with: "3f9a2c1b0"),
        exactName.replacing("3f9a2c1b", with: "3f9a2c1g"),
    ])
    func anyOtherNameDoesNotParse(fileName: String) {
        #expect(BackupName(fileName: fileName) == nil)
    }

    // MARK: What may be removed

    @Test func keepsThirty() {
        let files = (1...35).map { file($0) }.shuffled()
        #expect(removable(files, last: name(35)) == [5, 4, 3, 2, 1].map { name($0) })
    }

    @Test(arguments: [UploadState.waiting, .iCloudFull, .unknown])
    func nothingWhileWaiting(upload: UploadState) {
        let files = (1...100).map { file($0, kind: .changes, upload: upload) }
        #expect(removable(files, last: name(100, kind: .changes), replaceable: Set(files.map(\.fileName))).isEmpty)
    }

    @Test func filesNotYetUploadedDoNotCountTowardsThirty() {
        let files = (1...30).map { file($0) } + (31...35).map { file($0, upload: .waiting) }
        #expect(removable(files, last: name(35)).isEmpty)
    }

    @Test func oldOnesGoWhileTheNewestIsStillWaiting() {
        let files = (1...31).map { file($0) } + [file(32, upload: .waiting)]
        #expect(removable(files, last: name(32)) == [name(1)])
    }

    @Test func otherInstallations() {
        let others = (1...30).map { file($0, kind: .changes, install: "00000000") }
        let own = (31...70).map { file($0) }
        let result = removable(others + own, last: name(70), replaceable: Set(others.map(\.fileName)))
        #expect(result == (31...40).reversed().map { name($0) })
    }

    @Test func fullestStays() {
        let old = file(1, workouts: 48, kind: .changes)
        let files = [old] + (2...41).map { file($0) }
        let result = removable(files, last: name(41), replaceable: [old.fileName])
        #expect(result == (2...11).reversed().map { name($0) })
    }

    @Test func onlyTheNewestOfTheFullestStays() {
        let files = (1...2).map { file($0, workouts: 48) } + (3...33).map { file($0) }
        #expect(removable(files, last: name(33)) == [name(3), name(1, workouts: 48)])
    }

    @Test func replaceable() {
        let files = [file(1), file(2, kind: .changes), file(3)]
        let second = name(2, kind: .changes)
        #expect(removable(files, last: name(3), replaceable: [second]) == [second])
    }

    @Test(arguments: [BackupKind.finished, .manual])
    func onlyABackupOfChangesIsReplaceable(kind: BackupKind) {
        let files = [file(1, kind: kind), file(2)]
        #expect(removable(files, last: name(2), replaceable: [name(1, kind: kind)]).isEmpty)
    }

    @Test func replaceableStaysWithoutANewerUploadedOwnFile() {
        let files = [file(1, kind: .changes), file(2, upload: .waiting), file(3, install: "00000000")]
        #expect(removable(files, last: name(2), replaceable: [name(1, kind: .changes)]).isEmpty)
    }

    /// Two files of the same second: neither is newer, so neither replaces the other.
    @Test func replaceableStaysBesideAFileOfTheSameDate() {
        let files = [file(1, workouts: 1, kind: .changes), file(1, kind: .changes)]
        let result = removable(files, last: files[1].fileName, replaceable: Set(files.map(\.fileName)))
        #expect(result.isEmpty)
    }

    @Test func filesOfTheSameDateAreOrderedByName() {
        let tied = [file(1, kind: .changes), file(1, kind: .manual)]
        let files = tied + (2...30).map { file($0) }
        #expect(removable(files, last: name(30)) == [name(1, kind: .changes)])
        #expect(removable(files.reversed(), last: name(30)) == [name(1, kind: .changes)])
    }

    // MARK: A wrong clock

    @Test(arguments: [nil, "My backup.json"])
    func nothingGoesWithoutKnowingTheLastBackup(last: String?) {
        let files = (1...35).map { file($0) }
        #expect(removable(files, last: last).isEmpty)
    }

    /// Review Focus 2: the clock was set back, so the backup just written looks like the oldest.
    @Test func clockSetBack() {
        let files = (1...35).map { file($0, kind: .changes) }
        let first = name(1, kind: .changes)
        #expect(removable(files, last: first, replaceable: [first]).isEmpty)
    }

    /// The new one hasn't gone up, so the one before it is the newest content iCloud has.
    @Test func clockSetBackWhileTheNewBackupIsWaiting() {
        let files = [file(1), file(2, upload: .waiting)] + (10...39).map { file($0) }
        #expect(removable(files, last: name(2)).isEmpty)
    }

    /// A file dated in the future is not a newer copy of anything.
    @Test func aFileFromTheFutureReplacesNothing() {
        let files = [file(1, kind: .changes), file(2, kind: .changes, upload: .waiting), file(100)]
        let result = removable(
            files, last: name(2, kind: .changes), replaceable: [name(1, kind: .changes)])
        #expect(result.isEmpty)
    }

    @Test(arguments: [UploadState.uploaded, .waiting, .iCloudFull, .unknown])
    func aLaterOwnFileInAnyStateStopsRemoval(upload: UploadState) {
        let files = (1...35).map { file($0) } + [file(36, upload: upload)]
        #expect(removable(files, last: name(35)).isEmpty)
    }

    @Test func aLaterFileOfAnotherInstallationStopsNothing() {
        let files = (1...31).map { file($0) } + [file(100, install: "00000000")]
        #expect(removable(files, last: name(31)) == [name(1)])
    }

    /// Review Focus 5: a copy or a file the user renamed is theirs.
    @Test func renamed() {
        let copy = name(0).replacing(".json", with: " 2.json")
        let renamed = [copy, "My backup.json"].map { StoredFile(fileName: $0, upload: .uploaded) }
        let files = renamed + (1...31).map { file($0) }
        #expect(removable(files, last: name(31), replaceable: Set(renamed.map(\.fileName))) == [name(1)])
    }
}
