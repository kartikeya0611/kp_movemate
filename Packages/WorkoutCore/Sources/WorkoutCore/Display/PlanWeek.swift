import Foundation
import SwiftData

/// What the Plan tab says about one Monday-to-Sunday week: which days are done, which is next and what was trained.
/// Nothing is stored, so changing, reordering or removing days changes the answer by itself.
@MainActor
public struct PlanWeek {
    /// The plan days with a finished workout this week.
    public let done: Set<PersistentIdentifier>
    /// The first day in plan order that isn't done; nil when all are done or there are no days.
    public let next: PlanDay?
    /// False without days.
    public let isAllDone: Bool
    public let trained: Set<BodyPart>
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
        trained = TrainedParts.parts(in: thisWeek, targets: targets)
        workoutDates = WeekProgress.daysWithWorkouts(thisWeek, weekContaining: now, calendar: calendar)
    }

    /// The parts that only the workouts `ids` trained in the week of `now`: empty when others trained them all, nil when
    /// none of the workouts is in that week (any more). Always asked of the workouts as they are now, so one that was
    /// changed or deleted since adds only what is left of it.
    public static func added(
        by ids: Set<UUID>, in workouts: [Workout], now: Date, targets: MuscleTargets, calendar: Calendar = .current
    ) -> Set<BodyPart>? {
        let thisWeek = WeekProgress.finished(workouts, inWeekOf: now, calendar: calendar)
        let new = thisWeek.filter { ids.contains($0.id) }
        guard !new.isEmpty else { return nil }
        let others = thisWeek.filter { !ids.contains($0.id) }
        return TrainedParts.parts(in: new, targets: targets)
            .subtracting(TrainedParts.parts(in: others, targets: targets))
    }
}
