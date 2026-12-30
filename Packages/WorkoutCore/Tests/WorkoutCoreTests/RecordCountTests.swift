import Foundation
import Testing
@testable import WorkoutCore

struct RecordCountTests {
    /// The latest of `workouts`, each a list of kilograms and reps, against the one before.
    private func count(_ workouts: [[(Double, Int)]]) throws -> (count: RecordCount, result: String) {
        let progress = ExerciseProgress(
            exerciseID: UUID(), name: "Made-up",
            workouts: try workouts.enumerated().map { index, sets in
                (UUID(), Date(timeIntervalSince1970: Double(index) * 86_400),
                 try sets.map { try #require(BestSet(weightKg: $0.0, reps: $0.1)) })
            })
        let new = try #require(progress.sessions.last)
        let old = try #require(progress.sessions.dropLast().last)
        return (progress.count(from: old, to: new), progress.resultText(new))
    }

    @Test func aHeavierSetCountsTheWeight() throws {
        let (count, result) = try count([[(22, 12)], [(24, 10)]])
        #expect(count.text(at: 0) == "22 kg × 10")
        #expect(count.text(at: 0.3) == "22 kg × 10")
        #expect(count.text(at: 0.5) == "23 kg × 10")
        #expect(count.text(at: 1) == "24 kg × 10")
        #expect(count.text(at: 1) == result)
    }

    @Test func moreRepsCountTheReps() throws {
        let (count, result) = try count([[(8, 12)], [(8, 14)]])
        #expect(count.text(at: 0) == "8 kg × 12")
        #expect(count.text(at: 0.5) == "8 kg × 13")
        #expect(count.text(at: 1) == result)
    }

    @Test func withoutWeightItCountsAllReps() throws {
        let (count, result) = try count([[(0, 10), (0, 10)], [(0, 12), (0, 12)]])
        #expect(count.text(at: 0) == "20 reps")
        #expect(count.text(at: 0.5) == "22 reps")
        #expect(count.text(at: 1) == "24 reps")
        #expect(count.text(at: 1) == result)
    }

    @Test func unevenWeightsCountHalfKilosAndTheEndsAreExact() throws {
        let (count, result) = try count([[(20, 8)], [(21.25, 8)]])
        #expect(count.text(at: 0.5) == "20.5 kg × 8")
        #expect(count.text(at: 0.99) == "21 kg × 8")
        #expect(count.text(at: 1) == result)
        // An animation can overshoot.
        #expect(count.text(at: 1.2) == result)
        #expect(count.text(at: -0.1) == "20 kg × 8")
    }
}
