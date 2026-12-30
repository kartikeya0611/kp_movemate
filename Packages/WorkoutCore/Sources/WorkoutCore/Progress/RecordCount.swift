/// A new best counting up from the one before, for the finish screen: "22 kg × 10", "23 kg × 10", "24 kg × 10".
public struct RecordCount: Hashable, Sendable {
    /// What counts, and what stands still beside it.
    enum Kind: Hashable, Sendable {
        case weight(reps: Int), reps(weightKg: Double), totalReps
    }

    private let kind: Kind
    private let from: Double
    private let to: Double

    init(_ kind: Kind, from: Double, to: Double) {
        self.kind = kind
        self.from = from
        self.to = to
    }

    /// `progress` goes from 0 to 1, where the text is the record's own result.
    public func text(at progress: Double) -> String {
        let value = value(at: min(max(progress, 0), 1))
        return switch kind {
        case .weight(let reps): "\(WorkoutSummary.weightLabel(value, unit: " kg")) × \(reps)"
        case .reps(let weightKg): "\(WorkoutSummary.weightLabel(weightKg, unit: " kg")) × \(Int(value))"
        case .totalReps: ExerciseProgress.repsText(Int(value))
        }
    }

    /// Whole numbers on the way, or half kilos between weights that aren't whole; both ends exact.
    private func value(at progress: Double) -> Double {
        if progress == 0 { return from }
        if progress == 1 { return to }
        let steps = from == from.rounded() && to == to.rounded() ? 1.0 : 2.0
        let value = ((from + (to - from) * progress) * steps).rounded(.down) / steps
        return max(value, from)
    }
}
