/// A set as Progress and History compare it. `weightKg` 0 means bodyweight.
public struct BestSet: Hashable, Sendable {
    public let weightKg: Double
    public let reps: Int

    /// Nil without reps, so a failed 100 kg × 0 never becomes the best.
    public init?(weightKg: Double?, reps: Int?) {
        guard let reps, reps > 0 else { return nil }
        self.weightKg = weightKg ?? 0
        self.reps = reps
    }

    /// Heavier wins; at the same weight, more reps.
    public func isBetter(than other: BestSet) -> Bool {
        weightKg != other.weightKg ? weightKg > other.weightKg : reps > other.reps
    }

    /// "55 kg × 11", or "BW × 9".
    public var text: String {
        let weight = weightKg == 0 ? "BW" : "\(WorkoutSummary.formatWeight(weightKg)) kg"
        return "\(weight) × \(reps)"
    }

    /// The Epley estimate. It only draws a line and sorts; it is never shown and never decides a record.
    var strength: Double {
        weightKg * (1 + Double(reps) / 30)
    }
}
