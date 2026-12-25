import Testing
import WorkoutCore

struct ChartTicksTests {
    @Test("Whole numbers, at most 4, around every value", arguments: [
        ([47.5, 52.5, 55], [45, 50, 55]),
        ([6, 7, 9], [6, 7, 8, 9]),
        ([15, 24], [15, 20, 25]),
        ([2.5, 120], [0, 50, 100, 150]),
        ([50, 50], [49, 50, 51]),
        ([1, 1], [0, 1, 2]),
        ([52.5, 52.5], [52, 53])
    ] as [([Double], [Double])])
    func ticks(data: [Double], expected: [Double]) {
        #expect(ChartTicks.values(for: data) == expected)
    }

    @Test func noValuesGiveNoTicks() {
        #expect(ChartTicks.values(for: []).isEmpty)
    }
}
