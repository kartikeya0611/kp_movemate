import Foundation

/// Copies a stored workout into the plain values of a `WorkoutSnapshot`.
@MainActor
public enum SnapshotBuilder {
    /// The workout with its exercises and rows in on-screen order. The change times are left nil.
    public static func info(for workout: Workout) -> WorkoutSnapshot.Info {
        WorkoutSnapshot.Info(
            id: workout.id,
            title: workout.title,
            planDayID: workout.planDay?.id,
            startedAt: workout.startedAt,
            exercises: workout.sortedExercises.map(slot)
        )
    }

    private static func slot(for item: WorkoutExercise) -> WorkoutSnapshot.Slot {
        // A left/right pair shares its set index, so counting indexes counts the pair once.
        let setCount = Set(item.sets.filter { $0.setType == .normal }.map(\.setIndex)).count
        return WorkoutSnapshot.Slot(
            id: item.id,
            exerciseID: item.exercise?.id,
            name: item.exercise?.name ?? "Exercise",
            kind: item.exercise?.kind ?? .strength,
            sortOrder: item.sortOrder,
            targetSets: item.targetSets,
            repRangeLow: item.repRangeLow,
            repRangeHigh: item.repRangeHigh,
            restSeconds: item.restSeconds,
            notes: item.notes,
            rows: item.sortedSets.map { row(for: $0, setCount: setCount) }
        )
    }

    private static func row(for set: WorkoutSet, setCount: Int) -> WorkoutSnapshot.Row {
        WorkoutSnapshot.Row(
            id: set.id,
            number: WorkoutSession.setNumber(set),
            setCount: setCount,
            setIndex: set.setIndex,
            rowOrder: set.rowOrder,
            type: set.setType,
            side: set.side,
            values: SetValues(
                weightKg: set.weightKg,
                reps: set.reps,
                durationMinutes: set.durationMinutes,
                speedKmh: set.speedKmh,
                inclinePercent: set.inclinePercent
            ),
            completedAt: set.completedAt,
            restAfterTick: RestRules.restSeconds(afterTicking: set)
        )
    }
}
