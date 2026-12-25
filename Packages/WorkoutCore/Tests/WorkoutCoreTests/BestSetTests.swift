import Testing
@testable import WorkoutCore

struct BestSetTests {
    private func set(_ kg: Double?, _ reps: Int?) throws -> BestSet {
        try #require(BestSet(weightKg: kg, reps: reps))
    }

    @Test func heavierWinsThenMoreReps() throws {
        #expect(try set(55, 8).isBetter(than: set(52.5, 12)))
        #expect(try !set(52.5, 12).isBetter(than: set(55, 8)))
        #expect(try set(55, 11).isBetter(than: set(55, 10)))
        #expect(try !set(55, 10).isBetter(than: set(55, 10)))
    }

    @Test(arguments: [nil, 0] as [Int?])
    func noRepsIsNoSet(reps: Int?) {
        #expect(BestSet(weightKg: 100, reps: reps) == nil)
    }

    @Test(arguments: [nil, 0] as [Double?])
    func noWeightIsBodyweight(kg: Double?) throws {
        #expect(try set(kg, 9).weightKg == 0)
        #expect(try set(kg, 9).text == "BW × 9")
    }

    @Test func textAndStrength() throws {
        #expect(try set(55, 11).text == "55 kg × 11")
        #expect(try set(72.5, 8).text == "72.5 kg × 8")
        #expect(try set(60, 10).strength == 80)
    }
}
