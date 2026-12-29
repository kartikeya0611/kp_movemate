import Foundation
import Testing
@testable import WorkoutCore

struct UnusableFilesTests {
    /// A class, because `#expect` can't call what changes a struct.
    private final class Screen {
        private var unusable = UnusableFiles()
        func reads(_ files: [StoredFile]) -> Bool { unusable.areWorthReading(files) }
        func found(_ skipped: [SkippedBackup]) { unusable.found(skipped) }
    }

    private static let damaged = [SkippedBackup(date: nil, message: "This backup is damaged.")]
    private static let notOpened = damaged + [
        SkippedBackup(date: nil, message: "This backup can't be read.", mayWorkLater: true),
    ]

    private func files(_ names: String..., upload: UploadState = .uploaded) -> [StoredFile] {
        names.map { StoredFile(fileName: $0, upload: upload) }
    }

    @Test func filesThatWereReadAreOnlyReadAgainWhenTheListChanges() {
        let screen = Screen()
        #expect(screen.reads(files("a", "b")))
        screen.found(Self.damaged)
        for _ in 0..<50 { #expect(screen.reads(files("b", "a")) == false) }

        #expect(screen.reads(files("a", "b", "c")), "one has arrived")
        screen.found(Self.damaged)
        #expect(screen.reads(files("a", "b", "c")) == false)
        #expect(screen.reads(files("a", "b", "c", upload: .waiting)), "one was replaced")
        screen.found(Self.damaged)
        #expect(screen.reads(files("a")), "some are gone")
    }

    @Test func anEmptyFolderIsLookedAtOnce() {
        let screen = Screen()
        #expect(screen.reads([]))
        screen.found([])
        #expect(screen.reads([]) == false)
        #expect(screen.reads(files("a")))
    }

    /// It was offline or still arriving. It is tried again for as long as the screen is open, but less and less often.
    @Test func aFileThatCouldNotBeOpenedIsTriedAgain() {
        let screen = Screen()
        var tries: [Int] = []
        for look in 0..<45 where screen.reads(files("a", "b")) {
            screen.found(Self.notOpened)
            tries.append(look)
        }
        #expect(tries == [0, 1, 3, 7, 15, 25, 35])

        #expect(screen.reads(files("a", "b", "c")))
        screen.found(Self.notOpened)
        #expect(screen.reads(files("a", "b", "c")), "after a change it starts afresh")
        screen.found(Self.damaged)
        #expect(screen.reads(files("a", "b", "c")) == false, "it was opened, and is damaged")
    }
}
