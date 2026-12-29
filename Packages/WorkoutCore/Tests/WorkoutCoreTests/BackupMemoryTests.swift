import Foundation
import Testing
@testable import WorkoutCore

@MainActor
struct BackupMemoryTests {
    private let memory = BackupMemory(defaults: InMemoryDefaults())

    @Test func aFinishedWorkoutIsToldFromOtherChanges() {
        // Nothing is known yet, so the workouts already there don't count as new.
        #expect(memory.dataWasSaved(finishedCount: 5) == false)
        #expect(memory.dataWasSaved(finishedCount: 5) == false)
        #expect(memory.dataWasSaved(finishedCount: 6))
        #expect(memory.dataWasSaved(finishedCount: 6) == false)
        // One is deleted, and another finished.
        #expect(memory.dataWasSaved(finishedCount: 5) == false)
        #expect(memory.dataWasSaved(finishedCount: 6))
    }

    @Test func aChangeIsOwedAlsoWhenTheWorkoutsCannotBeCounted() {
        memory.finishedCount = 5
        #expect(memory.dataWasSaved(finishedCount: nil) == false)
        #expect(memory.hasChanges)
        #expect(memory.dataWasSaved(finishedCount: 6))
    }

    /// A build without backups was installed for a while, and nobody noted what was logged with it.
    @Test(arguments: [7, 4])
    func workoutsThatChangedUnnoticedAreOwedABackup(now count: Int) {
        memory.finishedCount = 5
        memory.lookedAtStore(finishedCount: 5)
        #expect(memory.hasChanges == false)
        memory.lookedAtStore(finishedCount: nil)
        #expect(memory.hasChanges == false)

        memory.lookedAtStore(finishedCount: count)
        #expect(memory.hasChanges)
        #expect(memory.dataWasSaved(finishedCount: count) == false, "the next save finishes none")
    }

    @Test func withoutAnEarlierCountNothingWasMissed() {
        memory.lookedAtStore(finishedCount: 5)
        #expect(memory.hasChanges == false)
        #expect(memory.finishedCount == nil)
    }

    @Test func openingTriesABackupUnlessAllIsWell() {
        #expect(memory.needsBackup)
        memory.last = LastBackup(
            fileName: "made-up.json", date: .now, checksum: "made-up",
            counts: BackupCounts(workouts: 1, planDays: 1, bodyMetrics: 1), kind: .manual, upload: .uploaded)
        #expect(memory.needsBackup == false)
        memory.problem = .offline
        #expect(memory.needsBackup)
        memory.problem = nil
        memory.hasChanges = true
        #expect(memory.needsBackup)
    }
}
