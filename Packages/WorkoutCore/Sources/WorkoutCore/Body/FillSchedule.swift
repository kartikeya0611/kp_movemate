/// When each muscle starts to fill, on the finish screen and then on Plan, in seconds from the start.
public struct FillSchedule: Hashable, Sendable {
    /// How long one muscle takes.
    public static let fill = 0.85
    /// From one start to the next on the finish screen, when there is time.
    public static let gap = 0.65
    /// The last muscle is full by then.
    public static let longest = 4.0

    private let count: Int
    private let step: Double

    public init(count: Int, gap: Double = Self.gap) {
        self.count = count
        step = count > 1 ? min(gap, (Self.longest - Self.fill) / Double(count - 1)) : 0
    }

    public func start(_ index: Int) -> Double {
        Double(index) * step
    }

    /// How full a muscle is at `time`, from 0 to 1. It fills quickly at first and slows down.
    public func level(_ index: Int, at time: Double) -> Double {
        let left = 1 - min(max((time - start(index)) / Self.fill, 0), 1)
        return 1 - left * left * left
    }

    /// When the last muscle is full; 0 without muscles.
    public var end: Double {
        // Adding up can come out a hair over the limit.
        count > 0 ? min(start(count - 1) + Self.fill, Self.longest) : 0
    }
}
