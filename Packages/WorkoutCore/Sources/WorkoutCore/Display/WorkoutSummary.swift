import Foundation

/// Numbers and text shown on the active workout screen and the History cards.
@MainActor
public enum WorkoutSummary {
    /// Total weight × reps of the ticked working sets (normal and drop; warm-ups excluded).
    /// A set without a weight (bodyweight) counts 0.
    public static func volumeKg(_ workout: Workout) -> Double {
        workout.sets.reduce(0) { total, set in
            guard set.isCompleted, set.setType != .warmup else { return total }
            return total + (set.weightKg ?? 0) * Double(set.reps ?? 0)
        }
    }

    /// Ticked sets out of all sets, warm-ups included. A left/right pair counts as one set (its right row).
    public static func setCounts(_ workout: Workout) -> (done: Int, total: Int) {
        setCounts(workout.sets)
    }

    /// Ticked sets out of all sets of one exercise, counted the same way.
    public static func setCounts(_ item: WorkoutExercise) -> (done: Int, total: Int) {
        setCounts(item.sets)
    }

    private static func setCounts(_ sets: [WorkoutSet]) -> (done: Int, total: Int) {
        // Finishing a workout deletes its unticked rows, which can still be listed a moment later.
        let rows = sets.filter { $0.isAlive && $0.side != .left }
        return (rows.filter(\.isCompleted).count, rows.count)
    }

    /// Whether the workout is a walk and nothing else. It then says no number of sets.
    public static func isCardioOnly(_ workout: Workout) -> Bool {
        workout.exercises.filter(\.isAlive).allSatisfy { $0.exercise?.kind == .cardio }
    }

    /// Ticked rows out of all rows of one exercise, 0...1, for the drawing that fills as sets are done.
    /// Unlike `setCounts`, a left and a right row each count, and so do warm-ups. No rows: 0.
    public static func tickedShare(_ item: WorkoutExercise) -> Double {
        guard item.isAlive else { return 0 }
        let rows = item.sets.filter(\.isAlive)
        guard !rows.isEmpty else { return 0 }
        return Double(rows.filter(\.isCompleted).count) / Double(rows.count)
    }

    /// The exercise's best ticked working set: the heaviest, ties broken by reps ("72.5 × 8").
    /// Rows without reps don't count. Bodyweight sets read "BW × 12". Cardio reads "15 min · 5.5 km/h".
    /// Nil when no working set counts.
    public static func bestSetText(_ item: WorkoutExercise) -> String? {
        if item.exercise?.kind == .cardio {
            guard let set = tickedWorkingSets(item).max(by: { ($0.durationMinutes ?? 0) < ($1.durationMinutes ?? 0) }) else { return nil }
            var parts: [String] = []
            if let minutes = set.durationMinutes { parts.append("\(formatWeight(minutes)) min") }
            if let speed = set.speedKmh { parts.append("\(formatWeight(speed)) km/h") }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }
        guard let best = bestSet(item) else { return nil }
        return "\(weightLabel(best.weightKg)) × \(best.reps)"
    }

    /// The best ticked working set of a strength exercise, as `BestSet` compares them. Nil when none has reps.
    public static func bestSet(_ item: WorkoutExercise) -> BestSet? {
        tickedWorkingSets(item)
            .compactMap { BestSet(weightKg: $0.weightKg, reps: $0.reps) }
            .max { $1.isBetter(than: $0) }
    }

    private static func tickedWorkingSets(_ item: WorkoutExercise) -> [WorkoutSet] {
        item.sortedSets.filter { $0.isCompleted && $0.setType != .warmup }
    }

    /// The set to do now, by the same rule the Watch uses (`SetQueue`): "Set 3 · Lat Pulldown",
    /// "Set 2 R · …" for a left/right row, or "Warm-up · …". Nil when nothing is left.
    public static func nextUpLabel(_ workout: Workout) -> String? {
        SetQueue.current(in: SnapshotBuilder.info(for: workout).exercises)?.nextLabel
    }

    /// Kilograms without a trailing ".0": "70", "72.5". Fixed locale so it never prints "72,5".
    public nonisolated static func formatWeight(_ kg: Double) -> String {
        kg.formatted(
            .number
                .precision(.fractionLength(0...2))
                .grouping(.never)
                .locale(Locale(identifier: "en_US_POSIX"))
        )
    }

    /// A set's weight as History prints it: "72.5", or "BW" for none or 0 kg. `unit` follows a number only.
    public nonisolated static func weightLabel(_ kg: Double?, unit: String = "") -> String {
        guard let kg, kg != 0 else { return "BW" }
        return formatWeight(kg) + unit
    }

    /// True when the exercise has set rows and every one is ticked.
    public static func isComplete(_ item: WorkoutExercise) -> Bool {
        !item.sets.isEmpty && item.sets.allSatisfy(\.isCompleted)
    }
}
