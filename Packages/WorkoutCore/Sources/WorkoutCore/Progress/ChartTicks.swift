/// The lines of a chart's scale: whole numbers, 2 to 4 of them, reaching from below the lowest value to above the highest.
public enum ChartTicks {
    /// Lowest first. Empty without values.
    public static func values(for data: [Double]) -> [Double] {
        guard let lowest = data.min(), let highest = data.max() else { return [] }
        // Steps of 1, 2, 5, 10, 20, 50, … until 4 lines are enough.
        var magnitude = 1.0
        while true {
            for step in [1, 2, 5].map({ $0 * magnitude }) {
                var lower = (lowest / step).rounded(.down)
                var upper = (highest / step).rounded(.up)
                if lower == upper {
                    // Every value is the same: keep the line in the middle.
                    lower -= 1
                    upper += 1
                }
                if upper - lower <= 3 {
                    return stride(from: lower, through: upper, by: 1).map { $0 * step }
                }
            }
            magnitude *= 10
        }
    }
}
