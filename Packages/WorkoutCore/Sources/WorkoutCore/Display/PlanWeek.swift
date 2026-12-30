import Foundation
import SwiftData

/// What the Plan tab says about one Monday-to-Sunday week: which days are done, which is next and what was trained.
/// Nothing is stored, so changing, reordering or removing days changes the answer by itself.
@MainActor
public struct PlanWeek {
    /// A part whose step of `MuscleSets.step` went up.
    public struct Rise: Hashable, Sendable {
        /// 0 if it wasn't trained before.
        public let from: Int
        public let to: Int

        public init(from: Int, to: Int) {
            self.from = from
            self.to = to
        }
    }

    /// The plan days with a finished workout this week.
    public let done: Set<PersistentIdentifier>
    /// The first day in plan order that isn't done; nil when all are done or there are no days.
    public let next: PlanDay?
    /// False without days.
    public let isAllDone: Bool
    /// How strongly each trained part is coloured, by its sets this week: `MuscleSets.step`, never 0.
    public let steps: [BodyPart: Int]
    public var trained: Set<BodyPart> { Set(steps.keys) }
    /// The days (at start of day) with a finished workout, ones without a plan day included.
    public let workoutDates: Set<Date>

    /// `days` in plan order; `workouts` may hold other weeks and unfinished ones, which are ignored.
    /// Deleted models are skipped.
    public init(
        days: [PlanDay], workouts: [Workout], now: Date, targets: MuscleTargets, calendar: Calendar = .current
    ) {
        let thisWeek = WeekProgress.finished(workouts, inWeekOf: now, calendar: calendar)
        let done = Set(thisWeek.compactMap { workout in
            workout.planDay.flatMap { $0.isAlive ? $0.persistentModelID : nil }
        })
        let living = days.filter(\.isAlive)
        let next = living.first { !done.contains($0.persistentModelID) }

        self.done = done
        self.next = next
        isAllDone = next == nil && !living.isEmpty
        steps = Self.steps(in: thisWeek, targets: targets)
        workoutDates = WeekProgress.daysWithWorkouts(thisWeek, weekContaining: now, calendar: calendar)
    }

    /// The parts that the workouts `ids` took to a higher step in the week of `now`: empty when their sets change no
    /// colour, nil when none of the workouts is in that week (any more). Always asked of the workouts as they
    /// are now, so one that was changed or deleted since adds only what is left of it.
    public static func added(
        by ids: Set<UUID>, in workouts: [Workout], now: Date, targets: MuscleTargets, calendar: Calendar = .current
    ) -> [BodyPart: Rise]? {
        let thisWeek = WeekProgress.finished(workouts, inWeekOf: now, calendar: calendar)
        let new = thisWeek.filter { ids.contains($0.id) }
        guard !new.isEmpty else { return nil }
        let before = steps(in: thisWeek.filter { !ids.contains($0.id) }, targets: targets)
        return steps(in: thisWeek, targets: targets).reduce(into: [:]) { rises, entry in
            let from = before[entry.key] ?? 0
            if entry.value > from { rises[entry.key] = Rise(from: from, to: entry.value) }
        }
    }

    private static func steps(in workouts: [Workout], targets: MuscleTargets) -> [BodyPart: Int] {
        MuscleSets.counts(in: workouts, targets: targets).parts.mapValues { MuscleSets.step(Double($0)) }
    }
}
