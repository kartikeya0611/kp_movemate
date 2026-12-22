import Foundation
import SwiftData

/// Works out what a new set row should start with, from the last time the exercise was done.
@MainActor
public enum Prefill {
    /// Completed sets of `exercise` from the most recent finished workout with at least one completed working set of it
    /// (warm-up-only sessions are skipped; cardio sets count as working). Ticked rows without reps
    /// (cardio: without minutes) are ignored.
    /// Sorted by set index, then side (left, none, right). Empty when there is no history.
    /// With `before`, only workouts that started earlier count (editing a past workout must not
    /// read its own sets, or later ones).
    public static func previousSets(
        for exercise: Exercise, before: Date? = nil, in context: ModelContext
    ) throws -> [WorkoutSet] {
        let finished = FetchDescriptor<Workout>(
            predicate: #Predicate { $0.finishedAt != nil },
            sortBy: [
                SortDescriptor(\.startedAt, order: .reverse),
                SortDescriptor(\.finishedAt, order: .reverse),
            ]
        )
        let exerciseID = exercise.persistentModelID
        let isCardio = exercise.kind == .cardio
        // The dataset is small (one user), so filtering in memory is fine.
        for workout in try context.fetch(finished) {
            if let before, workout.startedAt >= before { continue }
            // A ticked row left blank (rows added while editing History start ticked) says nothing either.
            let matches = workout.sets.filter {
                $0.completedAt != nil && $0.exercise?.persistentModelID == exerciseID
                    && (isCardio ? $0.durationMinutes != nil : $0.reps != nil)
            }
            // A session with only warm-ups of this exercise says nothing about working weights.
            if matches.contains(where: { $0.setType != .warmup }) {
                return matches.sorted { lhs, rhs in
                    if lhs.setIndex != rhs.setIndex { return lhs.setIndex < rhs.setIndex }
                    return sideRank(lhs.side) < sideRank(rhs.side)
                }
            }
        }
        return []
    }

    /// The values a row (`setIndex`, `side`, `setType`) should start with, given `previous` from `previousSets`.
    public static func values(
        setIndex: Int, side: Side?, setType: SetType, from previous: [WorkoutSet]
    ) -> SetValues {
        // Cardio history carries a duration.
        if previous.contains(where: { $0.durationMinutes != nil }) {
            let match = previous.first { $0.setIndex == setIndex } ?? previous.last
            return match.map(cardioValues) ?? .empty
        }

        if setType == .warmup {
            let warmups = previous.filter { $0.setType == .warmup }
            return match(setIndex: setIndex, side: side, in: warmups).map(strengthValues) ?? .empty
        }

        let working = previous.filter { $0.setType != .warmup }
        let sameType = working.filter { $0.setType == setType }
        // Same type first (normal with normal, drop with drop), then the other working type.
        // Within a pool: same index (and side), else the last set (fewer sets last time).
        for pool in [sameType, working] {
            if let hit = match(setIndex: setIndex, side: side, in: pool) ?? lastSet(in: pool, side: side) {
                return strengthValues(hit)
            }
        }
        return .empty
    }

    /// The PREVIOUS column text: "70×10", "72.5×8", "BW×12", cardio "15 min · 5.5", or "—" when empty.
    public nonisolated static func previousText(_ values: SetValues, kind: ExerciseKind) -> String {
        switch kind {
        case .strength:
            guard let reps = values.reps else { return "—" }
            let weight = values.weightKg.map(trimmed) ?? "BW"
            return "\(weight)×\(reps)"
        case .cardio:
            guard let minutes = values.durationMinutes else { return "—" }
            var text = "\(trimmed(minutes)) min"
            if let speed = values.speedKmh { text += " · \(trimmed(speed))" }
            return text
        }
    }

    // MARK: - Helpers

    /// Same index and side first; otherwise the same index with no side (imported history has none).
    private static func match(setIndex: Int, side: Side?, in sets: [WorkoutSet]) -> WorkoutSet? {
        let sameIndex = sets.filter { $0.setIndex == setIndex }
        return sameIndex.first { $0.side == side } ?? sameIndex.first { $0.side == nil }
    }

    /// The set with the highest index, preferring the same side, then no side.
    private static func lastSet(in sets: [WorkoutSet], side: Side?) -> WorkoutSet? {
        guard let top = sets.map(\.setIndex).max() else { return nil }
        let last = sets.filter { $0.setIndex == top }
        return last.first { $0.side == side } ?? last.first { $0.side == nil } ?? last.last
    }

    private static func strengthValues(_ set: WorkoutSet) -> SetValues {
        SetValues(weightKg: set.weightKg, reps: set.reps)
    }

    private static func cardioValues(_ set: WorkoutSet) -> SetValues {
        SetValues(
            durationMinutes: set.durationMinutes, speedKmh: set.speedKmh, inclinePercent: set.inclinePercent
        )
    }

    private static func sideRank(_ side: Side?) -> Int {
        switch side {
        case .left: 0
        case nil: 1
        case .right: 2
        }
    }

    /// 70 -> "70", 72.5 -> "72.5" (always a point, as in `WorkoutSummary.formatWeight`).
    private nonisolated static func trimmed(_ value: Double) -> String {
        WorkoutSummary.formatWeight(value)
    }
}
