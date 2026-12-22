import Foundation

extension WorkoutSession {
    /// The SET column text: "W" for a warm-up, "D" for a drop set, otherwise the 1-based set number,
    /// with "L" / "R" for a unilateral row ("1", "1 L", "1 R").
    nonisolated public static func setLabel(_ set: WorkoutSet) -> String {
        switch set.setType {
        case .warmup: return "W"
        case .drop: return "D"
        case .normal:
            let number = "\(set.setIndex + 1)"
            switch set.side {
            case .left: return number + " L"
            case .right: return number + " R"
            case nil: return number
            }
        }
    }
}
