import Foundation

/// How far each exercise of a workout is. The live workout screen compares two of these to notice that an exercise
/// was finished, added or removed, and whether its drawing flashes.
@MainActor
public struct SetProgress: Equatable {
    private struct Item: Equatable {
        var ticked: Int
        var isComplete: Bool
        var lastTick: Date?
    }

    private var items: [UUID: Item] = [:]

    /// How old a tick may be to still flash. A tick from the Watch can take a moment to arrive.
    private static let flashLimit: TimeInterval = 5

    public init(_ workout: Workout) {
        guard workout.isAlive else { return }
        // A deleted exercise can still be listed for a moment, and its properties must not be read.
        for item in workout.exercises where item.isAlive {
            let ticks = item.sets.filter(\.isAlive).compactMap(\.completedAt)
            items[item.id] = Item(
                ticked: ticks.count, isComplete: WorkoutSummary.isComplete(item), lastTick: ticks.max())
        }
    }

    public var all: Set<UUID> { Set(items.keys) }

    /// The exercises whose every row is ticked.
    public var completed: Set<UUID> { Set(items.filter(\.value.isComplete).keys) }

    /// The exercises whose drawings flash: those a tick has finished since `old`, here or on the Watch.
    /// Not when deleting the last unticked row finished it, nor when the tick is a while ago (the app was away),
    /// nor under Reduce Motion.
    public func finishedByTick(since old: SetProgress, at now: Date, reduceMotion: Bool) -> Set<UUID> {
        guard !reduceMotion else { return [] }
        let finished = items.filter { id, item in
            guard item.isComplete, let before = old.items[id], !before.isComplete, let lastTick = item.lastTick
            else { return false }
            return item.ticked > before.ticked && now.timeIntervalSince(lastTick) <= Self.flashLimit
        }
        return Set(finished.keys)
    }
}
