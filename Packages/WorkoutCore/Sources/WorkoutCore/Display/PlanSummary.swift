import Foundation

/// Text and numbers shown on the plan screens.
@MainActor
public enum PlanSummary {
    /// Rough session length: each strength set takes ~45 s plus its rest; each cardio item takes 15 min.
    /// Rounded to the nearest 5 minutes.
    public static func estimatedMinutes(for day: PlanDay) -> Int {
        var seconds = 0
        for item in day.exercises where item.isAlive {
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

    /// "3 sets × 8–12 · rest 2:30". Cardio items show their notes instead (for example the walk's speed and incline).
    public static func setsLine(for item: PlanExercise) -> String {
        if item.exercise?.kind == .cardio {
            return displayNotes(item.notes) ?? "Cardio"
        }
        return setsLine(
            sets: item.targetSets, low: item.repRangeLow, high: item.repRangeHigh, restSeconds: item.restSeconds)
    }

    /// The same for an exercise in a workout. Nil for cardio, whose note is shown anyway, and when it has no target
    /// (imported history).
    public static func setsLine(for item: WorkoutExercise) -> String? {
        guard item.isAlive, item.targetSets > 0, item.exercise?.kind != .cardio else { return nil }
        return setsLine(
            sets: item.targetSets, low: item.repRangeLow, high: item.repRangeHigh, restSeconds: item.restSeconds)
    }

    private static func setsLine(sets count: Int, low: Int?, high: Int?, restSeconds: Int) -> String {
        let sets = count == 1 ? "1 set" : "\(count) sets"
        let reps: String? = switch (low, high) {
        case let (low?, high?) where low == high: "\(low)"
        case let (low?, high?): "\(low)–\(high)"
        case let (low?, nil): "\(low)"
        case let (nil, high?): "\(high)"
        case (nil, nil): nil
        }
        let work = reps.map { "\(sets) × \($0)" } ?? sets
        return "\(work) · rest \(formatRest(seconds: restSeconds))"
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
