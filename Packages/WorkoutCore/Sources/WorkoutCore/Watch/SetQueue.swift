import Foundation

/// A row waiting to be done, with its exercise, and the texts that describe it.
public struct QueuedSet: Equatable, Sendable {
    public let slot: WorkoutSnapshot.Slot
    public let row: WorkoutSnapshot.Row

    public init(slot: WorkoutSnapshot.Slot, row: WorkoutSnapshot.Row) {
        self.slot = slot
        self.row = row
    }

    /// The heading for this set: "Set 2 of 3", "Set 2 of 3 · L", "Warm-up" or "Drop set".
    public var title: String {
        let name = switch row.type {
        case .normal: "Set \(row.number) of \(row.setCount)"
        case .warmup: "Warm-up"
        case .drop: "Drop set"
        }
        return switch row.side {
        case .left: name + " · L"
        case .right: name + " · R"
        case nil: name
        }
    }

    /// The set and its exercise: "Set 3 · Lat Pulldown", "Set 1 L · …", "Warm-up · …" or "Drop set · …".
    public var nextLabel: String {
        let side = switch row.side {
        case .left: " L"
        case .right: " R"
        case nil: ""
        }
        let name = switch row.type {
        case .normal: "Set \(row.number)\(side)"
        case .warmup: "Warm-up"
        case .drop: "Drop set"
        }
        return "\(name) · \(slot.name)"
    }

    /// The row's numbers: "70 kg × 10", "BW × 12" or "15 min · 5.5 km/h". A missing number reads "–".
    public var valuesText: String {
        let values = row.values
        switch slot.kind {
        case .strength:
            let weight = values.weightKg.map { "\(WorkoutSummary.formatWeight($0)) kg" } ?? "BW"
            let reps = values.reps.map(String.init) ?? "–"
            return "\(weight) × \(reps)"
        case .cardio:
            let minutes = values.durationMinutes.map(WorkoutSummary.formatWeight) ?? "–"
            let speed = values.speedKmh.map(WorkoutSummary.formatWeight) ?? "–"
            return "\(minutes) min · \(speed) km/h"
        }
    }
}

/// Picks the set to do now and the one after it. The phone and the Watch share this rule.
///
/// Stay with the exercise ticked most recently while it has unticked rows, otherwise take the first
/// exercise in order that has some. Inside an exercise, take the first unticked row after the last
/// ticked one, or else the first unticked row, so a skipped warm-up never blocks.
public enum SetQueue {
    /// The set to do now, or nil when every row is ticked. `slots` and their rows are in on-screen order.
    public static func current(in slots: [WorkoutSnapshot.Slot]) -> QueuedSet? {
        guard let (slot, row) = currentPosition(in: slots) else { return nil }
        return QueuedSet(slot: slots[slot], row: slots[slot].rows[row])
    }

    /// The set that becomes current once the current one is ticked, or nil if there is none.
    public static func next(in slots: [WorkoutSnapshot.Slot]) -> QueuedSet? {
        guard let (slot, row) = currentPosition(in: slots) else { return nil }
        // Pretend the current row was just ticked, later than every real tick.
        var afterTick = slots
        afterTick[slot].rows[row].completedAt = .distantFuture
        guard let (nextSlot, nextRow) = currentPosition(in: afterTick) else { return nil }
        // Read from the original slots, so the pretend tick is not handed to the caller.
        return QueuedSet(slot: slots[nextSlot], row: slots[nextSlot].rows[nextRow])
    }

    /// Where the current set is: the index of its exercise and of its row.
    private static func currentPosition(in slots: [WorkoutSnapshot.Slot]) -> (slot: Int, row: Int)? {
        if let latest = latestTickedSlot(in: slots), let row = nextRow(in: slots[latest]) {
            return (latest, row)
        }
        for (index, slot) in slots.enumerated() {
            if let row = nextRow(in: slot) {
                return (index, row)
            }
        }
        return nil
    }

    /// The exercise holding the latest tick; on equal times, the later exercise.
    private static func latestTickedSlot(in slots: [WorkoutSnapshot.Slot]) -> Int? {
        var latest: (index: Int, date: Date)?
        for (index, slot) in slots.enumerated() {
            guard let date = slot.rows.compactMap(\.completedAt).max() else { continue }
            if let latest, date < latest.date { continue }
            latest = (index, date)
        }
        return latest?.index
    }

    /// The first unticked row after the last ticked one; if there is none, the first unticked row.
    private static func nextRow(in slot: WorkoutSnapshot.Slot) -> Int? {
        let rows = slot.rows
        let afterLastTick = rows.lastIndex { $0.completedAt != nil }.map { $0 + 1 } ?? 0
        return rows[afterLastTick...].firstIndex { $0.completedAt == nil }
            ?? rows.firstIndex { $0.completedAt == nil }
    }
}
