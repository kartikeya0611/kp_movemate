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
