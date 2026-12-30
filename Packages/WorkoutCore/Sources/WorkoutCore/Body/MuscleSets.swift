import Foundation

/// How many sets each muscle and each part got, this week or a week on average over four.
@MainActor
public struct MuscleSets {
    public enum Range: Sendable, CaseIterable {
        /// Monday to Sunday.
        case thisWeek
        /// This week and the three before it.
        case fourWeeks

        nonisolated var weeks: Int {
            switch self {
            case .thisWeek: 1
            case .fourWeeks: 4
            }
        }
    }

    public struct Row: Identifiable, Hashable, Sendable {
        public struct Part: Hashable, Sendable {
            public let part: BodyPart
            public let sets: Double
        }

        public var id: Muscle { muscle }
        public let muscle: Muscle
        /// Sets a week; the average for `fourWeeks`.
        public let sets: Double
        /// The trained parts, only when they say more than `sets` does: at least one of them got fewer.
        public let parts: [Part]
    }

    /// The weeks of `range`: from a Monday at 0:00 to the Monday after `now`, which is not part of it.
    public nonisolated static func interval(_ range: Range, now: Date, calendar: Calendar = .current) -> DateInterval {
        let firstDay = calendar.date(byAdding: .day, value: -7 * (range.weeks - 1), to: now) ?? now
        return DateInterval(
            start: CalendarWeek.interval(containing: firstDay, calendar: calendar).start,
            end: CalendarWeek.interval(containing: now, calendar: calendar).end)
    }

    /// Sets a week of every part that got any.
    public let perPart: [BodyPart: Double]
    /// Most sets first, ties in the order of `Muscle.allCases`; none without sets.
    public let rows: [Row]
    /// Muscles the plan trains that got no set in the range, in the order of `Muscle.allCases`.
    public let notTrained: [Muscle]

    /// `workouts` may hold other weeks and unfinished ones, which are ignored. Deleted models are skipped.
    public init(
        range: Range, workouts: [Workout], days: [PlanDay], now: Date, targets: MuscleTargets,
        calendar: Calendar = .current
    ) {
        let interval = Self.interval(range, now: now, calendar: calendar)
        let inRange = workouts.filter {
            // Not `interval.contains`: that would take the next Monday at 0:00 too.
            $0.isAlive && $0.isFinished && $0.startedAt >= interval.start && $0.startedAt < interval.end
        }
        let (partCounts, muscleCounts) = Self.counts(in: inRange, targets: targets)

        let weeks = Double(range.weeks)
        perPart = partCounts.mapValues { Double($0) / weeks }
        // Built in the muscles' order, which the sort keeps for ties.
        rows = Muscle.allCases.compactMap { muscle -> Row? in
            guard let count = muscleCounts[muscle] else { return nil }
            let trained = muscle.parts.filter { partCounts[$0] != nil }
            let differ = trained.count > 1 && trained.contains { partCounts[$0] != count }
            let parts = differ ? trained.map { Row.Part(part: $0, sets: Double(partCounts[$0] ?? 0) / weeks) } : []
            return Row(muscle: muscle, sets: Double(count) / weeks, parts: parts)
        }
        .sorted { $0.sets > $1.sets }

        let planned = Set(days.flatMap { TrainedParts.parts(of: $0, targets: targets) }.map(\.muscle))
        notTrained = Muscle.allCases.filter { planned.contains($0) && muscleCounts[$0] == nil }
    }

    /// The sets of every part and muscle that got any, in living workouts.
    static func counts(
        in workouts: [Workout], targets: MuscleTargets
    ) -> (parts: [BodyPart: Int], muscles: [Muscle: Int]) {
        var partCounts: [BodyPart: Int] = [:]
        var muscleCounts: [Muscle: Int] = [:]
        for workout in workouts {
            for set in CountedSet.all(in: workout) {
                let parts = set.parts(targets: targets)
                for part in parts {
                    partCounts[part, default: 0] += 1
                }
                for muscle in Set(parts.map(\.muscle)) {
                    muscleCounts[muscle, default: 0] += 1
                }
            }
        }
        return (partCounts, muscleCounts)
    }

    /// How strongly a number of sets is coloured: 0 for none, then 1 (1 to 4), 2 (5 to 7) and 3 (8 or more).
    /// An average counts as the nearest whole number, and any sets at all as at least the first step.
    public nonisolated static func step(_ sets: Double) -> Int {
        guard sets > 0 else { return 0 }
        return switch sets.rounded() {
        case ..<5: 1
        case ..<8: 2
        default: 3
        }
    }
}

/// One set as it counts for muscles: the ticked rows of one exercise slot with one
/// set number (left and right), warm-ups left out.
@MainActor
struct CountedSet {
    private struct Key: Hashable {
        let slot: UUID?
        let exercise: UUID?
        let setIndex: Int
    }

    let rows: [WorkoutSet]

    /// Nil when the exercise was deleted.
    var exercise: Exercise? {
        rows.first?.exercise.flatMap { $0.isAlive ? $0 : nil }
    }

    /// What the set trained; nothing for cardio and deleted exercises.
    func parts(targets: MuscleTargets) -> Set<BodyPart> {
        TrainedParts.parts(of: exercise, targets: targets)
    }

    /// In the order they were first ticked; sets ticked at the same moment keep their order on screen.
    static func all(in workout: Workout) -> [CountedSet] {
        let ticked = workout.sets
            .filter { $0.isAlive && $0.isCompleted && $0.setType != .warmup }
            .map { set in
                let slot = set.workoutExercise.flatMap { $0.isAlive ? $0 : nil }
                return (set: set, slot: slot, order: (
                    set.completedAt ?? .distantFuture, slot?.sortOrder ?? .max, set.rowOrder
                ))
            }
            .sorted { $0.order < $1.order }

        var keys: [Key] = []
        var rows: [Key: [WorkoutSet]] = [:]
        for (set, slot, _) in ticked {
            // Rows stored before slots existed are told apart by their exercise.
            let key = Key(
                slot: slot?.id,
                exercise: slot == nil ? set.exercise.flatMap { $0.isAlive ? $0.id : nil } : nil,
                setIndex: set.setIndex
            )
            if rows[key] == nil { keys.append(key) }
            rows[key, default: []].append(set)
        }
        return keys.map { CountedSet(rows: rows[$0] ?? []) }
    }
}
