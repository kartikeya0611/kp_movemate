import Foundation

extension WorkoutSession {
    /// The SET column text: "W" for a warm-up, "D" for a drop set, otherwise the 1-based set number,
    /// with "L" / "R" for a unilateral row ("1", "1 L", "1 R").
    nonisolated public static func setLabel(_ set: WorkoutSet) -> String {
        switch set.setType {
        case .warmup: return "W"
        case .drop: return "D"
        case .normal:
            let number = "\(setNumber(set))"
            switch set.side {
            case .left: return number + " L"
            case .right: return number + " R"
            case nil: return number
            }
        }
    }

    /// The number shown for a normal set: its place among the exercise's normal sets (L/R pairs count once).
    /// Drop sets share the stored `setIndex` numbering (prefill relies on it) but show "D", so counting only
    /// normal sets keeps the shown numbers gap-free: "1, D, 2" rather than "1, D, 3".
    nonisolated static func setNumber(_ set: WorkoutSet) -> Int {
        guard let siblings = set.workoutExercise?.sets else { return set.setIndex + 1 }
        let earlierNormal = Set(
            siblings
                .filter { $0.isAlive && $0.setType == .normal && $0.setIndex < set.setIndex }
                .map(\.setIndex)
        )
        return earlierNormal.count + 1
    }
}
