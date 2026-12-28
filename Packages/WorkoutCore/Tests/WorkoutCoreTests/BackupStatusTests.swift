import Foundation
import Testing
@testable import WorkoutCore

struct BackupStatusTests {
    private static let british = Locale(identifier: "en_GB")
    private static let now = "2026-12-26T06:00:00Z"
    private static let lastWeek = "2026-12-20T14:12:00Z"

    private func calendar() throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Kolkata"))
        return calendar
    }

    private func date(_ iso: String) throws -> Date {
        try Date(iso, strategy: .iso8601)
    }

    private func status(
        folderName: String? = "Workout Backups", last iso: String? = lastWeek, upload: UploadState = .uploaded,
        problem: BackupProblem? = nil, isLowPower: Bool = false, isOnline: Bool = true
    ) throws -> BackupStatus {
        let last = try iso.map {
            LastBackup(
                fileName: "made up.json", date: try date($0), checksum: "00",
                counts: BackupCounts(workouts: 1, planDays: 1, bodyMetrics: 1), kind: .finished, upload: upload)
        }
        return BackupStatus(
            folderName: folderName, last: last, problem: problem, isLowPower: isLowPower, isOnline: isOnline,
            now: try date(Self.now), calendar: try calendar(), locale: Self.british)
    }

    // MARK: Rows

    @Test func withoutAFolderNothingIsSetUp() throws {
        let status = try status(folderName: nil, last: nil)
        #expect(status.folderName == nil)
        #expect(status.lastBackup == "Not yet")
        #expect(status.upload == nil)
        #expect(status.problem == nil)
        #expect(status.offersFolder == false)
    }

    @Test(arguments: [
        ("2026-12-26T05:00:00Z", "Today, 10:30"),
        ("2026-12-25T14:12:00Z", "Yesterday, 19:42"),
        (lastWeek, "20 Dec, 19:42"),
        (nil, "Not yet"),
    ] as [(String?, String)])
    func theLastBackupHasItsDayAndTime(iso: String?, text: String) throws {
        let status = try status(last: iso)
        #expect(status.lastBackup == text)
        #expect(status.folderName == "Workout Backups")
    }

    @Test func onlyAnUploadedBackupIsInICloud() throws {
        #expect(try status().upload == .uploaded)
        #expect(BackupStatus.Upload.uploaded.text == "Yes")
        for state in [UploadState.waiting, .iCloudFull, .unknown] {
            #expect(try status(upload: state).upload == .waiting(reason: nil))
        }
        #expect(BackupStatus.Upload.waiting(reason: nil).text == "Waiting")
        #expect(try status(last: nil).upload == nil)
    }

    @Test(arguments: [
        (true, true, "Low Power Mode is on"),
        (true, false, "Low Power Mode is on"),
        (false, false, "No internet"),
        (false, true, nil),
    ] as [(Bool, Bool, String?)])
    func waitingSaysWhy(isLowPower: Bool, isOnline: Bool, reason: String?) throws {
        let waiting = try status(upload: .waiting, isLowPower: isLowPower, isOnline: isOnline)
        #expect(waiting.upload == .waiting(reason: reason))
        #expect(waiting.problem == nil)
        #expect(try status(isLowPower: isLowPower, isOnline: isOnline).upload == .uploaded)
    }

    /// Whether the file is still in iCloud can't be told then, so neither "Yes" nor "Waiting" would be true.
    @Test(arguments: [BackupProblem.folderMissing, .accessWithdrawn, .notInICloudDrive, .iCloudOff])
    func nothingIsSaidAboutICloudWhileTheFolderCannotBeLookedAt(problem: BackupProblem) throws {
        #expect(try status(problem: problem).upload == nil)
    }

    // MARK: Problems

    @Test(arguments: [
        ("2026-12-26T05:00:00Z", "No backup since today"),
        ("2026-12-25T14:12:00Z", "No backup since yesterday"),
        (lastWeek, "No backup since 20 Dec"),
        ("2025-12-20T14:12:00Z", "No backup since 20 Dec 2025"),
        (nil, "No backup yet"),
    ] as [(String?, String)])
    func aProblemSaysSinceWhenThereIsNoBackup(iso: String?, title: String) throws {
        #expect(try status(last: iso, problem: .phoneFull).problem?.title == title)
    }

    /// The app doesn't try a refused folder again, so it mustn't say so.
    @Test func aRefusedFolderSaysWhatToDo() {
        let general = "The folder couldn't be used. Choose it again, or another one."
        #expect(BackupProblem.other("Made up").refusal == general)
        #expect(BackupProblem.offline.refusal == general)
        #expect(BackupProblem.notInICloudDrive.refusal
            == "Choose a folder in iCloud Drive. One on the iPhone would be lost with it.")
        #expect(BackupProblem.folderMissing.refusal == "The folder can't be found. Choose it again.")
    }

    @Test(arguments: [
        (.folderMissing, "The folder can't be found. Choose it again.", true),
        (.accessWithdrawn, "The app may not open the folder any more. Choose it again.", true),
        (.notInICloudDrive, "Choose a folder in iCloud Drive. One on the iPhone would be lost with it.", true),
        (.iCloudOff, "iCloud Drive is off. Turn it on in Settings, under your name.", false),
        (.iCloudFull, "Your iCloud storage is full. The backup is only on this iPhone.", false),
        (.phoneFull, "The iPhone has no space left.", false),
        (.proofFailed, "The backup didn't match your data. The app will try again.", false),
        (.offline, "Something went wrong. The app will try again.", false),
        (.other("NSCocoaErrorDomain 1"), "Something went wrong. The app will try again.", false),
    ] as [(BackupProblem, String, Bool)])
    func everyProblemSaysWhatToDo(problem: BackupProblem, advice: String, offersFolder: Bool) throws {
        let status = try status(problem: problem)
        #expect(status.problem?.advice == advice)
        #expect(status.offersFolder == offersFolder)
    }

    // MARK: The line on the Plan tab

    /// Each is how many hours ago it began.
    private func notice(
        failing: Double? = nil, waiting: Double? = nil, noFolder: Double? = nil
    ) throws -> BackupNotice? {
        let now = try date(Self.now)
        func since(_ hours: Double?) -> Date? { hours.map { now.addingTimeInterval(-$0 * 3600) } }
        return BackupNotice(
            failingSince: since(failing), waitingSince: since(waiting), noFolderSince: since(noFolder), now: now)
    }

    @Test func theLineComesAfterThreeDays() throws {
        #expect(try notice() == nil)
        #expect(try notice(failing: 71.9, waiting: 71.9, noFolder: 71.9) == nil)
        #expect(try notice(failing: 72) == .stopped)
        #expect(try notice(waiting: 72) == .notReachingICloud)
        #expect(try notice(noFolder: 72) == .stopped)
    }

    @Test func stoppedIsTheMoreImportantOne() throws {
        #expect(try notice(failing: 80, waiting: 100) == .stopped)
        #expect(try notice(failing: 10, waiting: 100) == .notReachingICloud)
    }

    @Test func theLineHasFixedWords() {
        #expect(BackupNotice.stopped.text == "Backups have stopped")
        #expect(BackupNotice.stopped.action == "Fix")
        #expect(BackupNotice.notReachingICloud.text == "Backups aren't reaching iCloud")
        #expect(BackupNotice.notReachingICloud.action == "See")
    }
}
