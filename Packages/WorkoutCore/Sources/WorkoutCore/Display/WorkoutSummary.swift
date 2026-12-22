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
        let rows = workout.sets.filter { $0.side != .left }
        return (rows.filter(\.isCompleted).count, rows.count)
    }

    /// The exercise's best ticked working set: the heaviest, ties broken by reps ("72.5 × 8").
    /// Bodyweight sets read "BW × 12". Cardio reads "15 min · 5.5 km/h". Nil when no working set is ticked.
    public static func bestSetText(_ item: WorkoutExercise) -> String? {
        let done = item.sortedSets.filter { $0.isCompleted && $0.setType != .warmup }
        if item.exercise?.kind == .cardio {
            guard let set = done.max(by: { ($0.durationMinutes ?? 0) < ($1.durationMinutes ?? 0) }) else { return nil }
            var parts: [String] = []
            if let minutes = set.durationMinutes { parts.append("\(formatWeight(minutes)) min") }
            if let speed = set.speedKmh { parts.append("\(formatWeight(speed)) km/h") }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }
        let best = done.max { lhs, rhs in
            let (lw, rw) = (lhs.weightKg ?? 0, rhs.weightKg ?? 0)
            return lw != rw ? lw < rw : (lhs.reps ?? 0) < (rhs.reps ?? 0)
        }
        guard let best else { return nil }
        let weight = best.weightKg.map(formatWeight) ?? "BW"
        return "\(weight) × \(best.reps ?? 0)"
    }

    /// The first unticked working row, by exercise order then row order: "Set 3 · Lat Pulldown",
    /// or "Set 2 R · …" for a left/right row. Nil when nothing is left.
    public static func nextUpLabel(_ workout: Workout) -> String? {
        for item in workout.sortedExercises {
            guard let set = item.sortedSets.first(where: { !$0.isCompleted && $0.setType != .warmup }) else { continue }
            let side = switch set.side {
            case .left: " L"
            case .right: " R"
            case nil: ""
            }
            let name = item.exercise?.name ?? "Exercise"
            if set.setType == .drop { return "Drop set · \(name)" }
            return "Set \(WorkoutSession.setNumber(set))\(side) · \(name)"
        }
        return nil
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

    /// True when the exercise has set rows and every one is ticked.
    public static func isComplete(_ item: WorkoutExercise) -> Bool {
        !item.sets.isEmpty && item.sets.allSatisfy(\.isCompleted)
    }
}
