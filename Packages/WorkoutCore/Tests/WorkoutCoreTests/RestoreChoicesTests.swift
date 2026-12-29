import Foundation
import Testing
@testable import WorkoutCore

struct RestoreChoicesTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 820_130_400)

    private func name(day: Int, workouts: Int = 4) -> BackupName {
        BackupName(
            date: Self.start.addingTimeInterval(Double(day) * 86_400), workouts: workouts, kind: .finished,
            install: "0123abcd")
    }

    private func files(_ names: [String]) -> [StoredFile] {
        names.map { StoredFile(fileName: $0, upload: .uploaded) }
    }

    private func candidate(_ fileName: String, day: Int) throws -> RestoreCandidate {
        let date = Self.start.addingTimeInterval(Double(day) * 86_400)
        let file = try BackupFile.read(makeBackupFile(makeFinishedBackupData(), at: date).bytes)
        return RestoreCandidate(
            fileName: fileName, header: file.header, data: file.data, checksum: "00", skipped: [], fullerDate: nil)
    }

    @Test func onlyALaterArrivalWithANewerDateCountsAsNewer() throws {
        let (older, newest, damaged) = (name(day: 1), name(day: 3), name(day: 4))
        var choices = RestoreChoices()
        #expect(choices.hasNewer == false)
        choices.listed(files([older, newest, damaged].map(\.fileName)))
        #expect(choices.hasNewer == false)
        #expect(choices.list.isEmpty)

        choices.foundNewest(try candidate(newest.fileName, day: 3))
        #expect(choices.hasNewer == false, "the damaged one was there already")

        choices.listed(files([older, newest, damaged, name(day: 2)].map(\.fileName)))
        #expect(choices.hasNewer == false, "an old one arrived late")
        #expect(choices.list == [newest, name(day: 2), older])

        choices.listed(files([older, newest, damaged, name(day: 5)].map(\.fileName)))
        #expect(choices.hasNewer)
        choices.foundNewest(try candidate(name(day: 5).fileName, day: 5))
        #expect(choices.hasNewer == false)
        #expect(choices.list == [name(day: 5), damaged, newest, older])
    }

    /// It arrived between the listing and the search.
    @Test func theChosenOneIsNeverNewerThanItself() throws {
        var choices = RestoreChoices()
        choices.listed([])
        // Named a second later than it was made, because the name was taken.
        var chosen = name(day: 1)
        chosen.date += 1
        choices.foundNewest(try candidate(chosen.fileName, day: 1))
        choices.listed(files([chosen.fileName]))
        #expect(choices.hasNewer == false)
        #expect(choices.list.isEmpty, "there is no other")
    }

    @Test func aRenamedNewestHasNoList() throws {
        var choices = RestoreChoices()
        let damaged = [name(day: 1), name(day: 2)].map(\.fileName)
        choices.listed(files(damaged + ["renamed.json"]))
        choices.foundNewest(try candidate("renamed.json", day: 0))
        #expect(choices.list.isEmpty)
        #expect(choices.hasNewer == false)
    }
}
