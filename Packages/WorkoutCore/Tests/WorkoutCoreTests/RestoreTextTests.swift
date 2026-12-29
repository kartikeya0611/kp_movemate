import Foundation
import Testing
@testable import WorkoutCore

struct RestoreTextTests {
    private static let british = Locale(identifier: "en_GB")
    private static let now = "2026-12-26T06:00:00Z"

    private func calendar() throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Kolkata"))
        return calendar
    }

    private func date(_ iso: String) throws -> Date {
        try Date(iso, strategy: .iso8601)
    }

    private func summary(
        _ data: BackupData, skipped: [SkippedBackup] = [], fullerDate: Date? = nil, refused: [SkippedBackup] = []
    ) throws -> RestoreSummary {
        let file = try BackupFile.read(makeBackupFile(data, at: date("2026-12-25T14:12:00Z")).bytes)
        let candidate = RestoreCandidate(
            fileName: "made up.json", header: file.header, data: file.data, checksum: "00", skipped: skipped,
            fullerDate: fullerDate)
        return RestoreSummary(
            candidate, refused: refused, now: try date(Self.now), calendar: try calendar(), locale: Self.british)
    }

    @Test func thePreviewSaysWhatIsInTheBackup() throws {
        var data = makeFinishedBackupData()
        let last = try #require(data.workouts.firstIndex { $0.title == "Arms" })
        data.workouts[last].startedAt = try date("2026-12-26T05:00:00Z")
        #expect(try summary(data) == RestoreSummary(
            date: "Yesterday, 19:42", workouts: "4", lastWorkout: "Arms, today", planDays: "3", bodyWeights: "3",
            notes: []))
    }

    @Test func aBackupWithoutWorkoutsHasNoLastOne() throws {
        var data = makeBackupData(workouts: 0)
        data.bodyMetrics = []
        let summary = try summary(data)
        #expect(summary.workouts == "0")
        #expect(summary.lastWorkout == "None")
        #expect(summary.bodyWeights == "0")
    }

    @Test func othersThatMatterAreNamed() throws {
        let damaged = SkippedBackup(date: try date("2026-12-26T05:00:00Z"), message: "This backup is damaged.")
        let chosen = SkippedBackup(date: try date("2026-12-20T05:00:00Z"), message: "This backup can't be read.")
        let renamed = SkippedBackup(date: nil, message: "This backup is damaged.")
        let summary = try summary(
            makeFinishedBackupData(), skipped: [damaged, damaged, renamed, renamed], fullerDate: date("2026-12-19T05:00:00Z"),
            refused: [chosen])
        #expect(summary.notes == [
            "The backup from 20 Dec can't be used. This backup can't be read.",
            "The backup from today can't be used. This backup is damaged.",
            "This backup is damaged.",
            "The backup from 19 Dec has more workouts.",
        ])
    }

    @Test func manyThatCannotBeUsedAreCounted() throws {
        let now = try date(Self.now)
        func sentences(_ days: [Int]) throws -> [String] {
            let backups = days.map {
                SkippedBackup(date: now.addingTimeInterval(Double(-$0) * 86_400), message: "This backup is damaged.")
            }
            return RestoreText.cannotBeUsed(
                backups, atMost: 3, now: now, calendar: try calendar(), locale: Self.british)
        }
        #expect(try sentences(Array(1...3)).count == 3)
        #expect(try sentences(Array(1...4)).last == "And 1 more.")
        #expect(try sentences(Array(1...30)) == [
            "The backup from yesterday can't be used. This backup is damaged.",
            "The backup from 24 Dec can't be used. This backup is damaged.",
            "The backup from 23 Dec can't be used. This backup is damaged.",
            "And 27 more.",
        ])
        // Those a sentence is about already aren't counted again.
        #expect(try sentences([1, 1, 2, 3, 3, 4, 4, 3]).last == "And 2 more.")
    }

    @Test func theListShowsTheTimeOnlyWhenADayComesTwice() throws {
        let backups = try [
            ("2026-12-26T05:00:00Z", 48), ("2026-12-24T14:12:00Z", 47), ("2026-12-24T03:00:00Z", 1),
            ("2025-12-24T03:00:00Z", 0),
        ].map { BackupName(date: try date($0.0), workouts: $0.1, kind: .finished, install: "0123abcd") }
        let lines = RestoreText.lines(
            backups, now: try date(Self.now), calendar: try calendar(), locale: Self.british)
        #expect(lines.map(\.fileName) == backups.map(\.fileName))
        #expect(lines.map(\.date) == ["Today", "24 Dec, 19:42", "24 Dec, 8:30", "24 Dec 2025"])
        #expect(lines.map(\.workouts) == ["48 workouts", "47 workouts", "1 workout", "0 workouts"])
    }

    @Test func oneOfSomethingIsSingular() {
        #expect(RestoreText.restored(BackupCounts(workouts: 48, planDays: 5, bodyMetrics: 12))
            == "48 workouts, 5 plan days and 12 body weights.")
        #expect(RestoreText.restored(BackupCounts(workouts: 1, planDays: 1, bodyMetrics: 1))
            == "1 workout, 1 plan day and 1 body weight.")
        #expect(RestoreText.restored(BackupCounts(workouts: 0, planDays: 0, bodyMetrics: 0))
            == "0 workouts, 0 plan days and 0 body weights.")
    }
}
