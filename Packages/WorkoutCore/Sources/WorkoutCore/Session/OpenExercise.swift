import Foundation

/// Which exercise is open on the live workout screen. One is open at a time; the others are closed to one line.
@MainActor
public enum OpenExercise {
    /// The exercise to open when the screen appears: the one holding the set to do now, by the same rule
    /// as the rest bar and the Watch (`SetQueue`). Nil when every set is ticked.
    public static func current(in workout: Workout) -> UUID? {
        SetQueue.current(in: SnapshotBuilder.info(for: workout).exercises)?.slot.id
    }

    /// The exercise to have open after sets were ticked or exercises were added or removed.
    /// The open one stays open until it is finished or removed; then the current one opens.
    /// - Parameter justCompleted: The exercises whose last unticked set was ticked in this change.
    public static func afterChange(open: UUID?, justCompleted: Set<UUID>, in workout: Workout) -> UUID? {
        // A deleted exercise can still be listed for a moment, and its properties must not be read.
        let living = workout.exercises.filter { !$0.isDeleted && $0.modelContext != nil }
        if let open, !justCompleted.contains(open), living.contains(where: { $0.id == open }) {
            return open
        }
        return current(in: workout)
    }
}
