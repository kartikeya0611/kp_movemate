import Foundation

/// Text and numbers shown on the plan screens.
@MainActor
public enum PlanSummary {
    /// Rough session length: each strength set takes ~45 s plus its rest; each cardio item takes 15 min.
    /// Rounded to the nearest 5 minutes.
    public static func estimatedMinutes(for day: PlanDay) -> Int {
        var seconds = 0
        for item in day.exercises {
            if item.exercise?.kind == .cardio {
                seconds += 15 * 60
            } else {
                seconds += item.targetSets * (45 + item.restSeconds)
            }
        }
        let minutes = Double(seconds) / 60
        return Int((minutes / 5).rounded(.toNearestOrAwayFromZero)) * 5
    }

    /// The target sets of everything but cardio.
    public static func setCount(for day: PlanDay) -> Int {
        guard day.isAlive else { return 0 }
        return day.exercises
            .filter { $0.isAlive && !($0.exercise?.isAlive == true && $0.exercise?.kind == .cardio) }
            .reduce(0) { $0 + $1.targetSets }
    }

    /// The most-trained muscles of the day, title-cased; ties keep the order they first appear in.
    public static func topMuscleGroups(for day: PlanDay, limit: Int = 3) -> [String] {
        var counts: [String: Int] = [:]
        var firstSeen: [String] = []
        for item in day.sortedExercises {
            for muscle in item.exercise?.primaryMuscles ?? [] where muscle != "cardio" {
                if counts[muscle] == nil { firstSeen.append(muscle) }
                counts[muscle, default: 0] += 1
            }
        }
        let ranked = firstSeen.enumerated().sorted { lhs, rhs in
            let (a, b) = (counts[lhs.element, default: 0], counts[rhs.element, default: 0])
            return a != b ? a > b : lhs.offset < rhs.offset
        }
        return ranked.prefix(limit).map { $0.element.capitalized }
    }

    /// "3 sets × 8–12 · rest 2:30". Cardio items show their notes instead (for example the walk's speed and incline).
    public static func setsLine(for item: PlanExercise) -> String {
        if item.exercise?.kind == .cardio {
            return displayNotes(item.notes) ?? "Cardio"
        }
        let sets = item.targetSets == 1 ? "1 set" : "\(item.targetSets) sets"
        let reps: String? = switch (item.repRangeLow, item.repRangeHigh) {
        case let (low?, high?) where low == high: "\(low)"
        case let (low?, high?): "\(low)–\(high)"
        case let (low?, nil): "\(low)"
        case let (nil, high?): "\(high)"
        case (nil, nil): nil
        }
        let work = reps.map { "\(sets) × \($0)" } ?? sets
        return "\(work) · rest \(formatRest(seconds: item.restSeconds))"
    }

    /// Seconds as "m:ss".
    public nonisolated static func formatRest(seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    /// Notes worth showing, or nil when empty or only whitespace.
    public nonisolated static func displayNotes(_ notes: String?) -> String? {
        guard let trimmed = notes?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}
