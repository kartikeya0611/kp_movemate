import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct WeekProgressTests {
    let ctx: ModelContext
    let pull: PlanDay
    let legs: PlanDay

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return calendar
    }

    init() throws {
        ctx = try makeContext()
        pull = PlanDay(name: "Pull", sortOrder: 0, notes: nil)
        legs = PlanDay(name: "Legs", sortOrder: 1, notes: nil)
        ctx.insert(pull)
        ctx.insert(legs)
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: hour, minute: minute))!
    }

    private func workout(_ day: PlanDay?, at start: Date, finished: Bool = true) -> Workout {
        let workout = Workout(
            planDay: day, title: day?.name ?? "Ad hoc", startedAt: start,
            finishedAt: finished ? start.addingTimeInterval(3600) : nil, source: .app
        )
        ctx.insert(workout)
        return workout
    }

    private var tuesday: Date { date(2026, 12, 22) }

    @Test func distinctPlanDaysCounted() {
        let workouts = [
            workout(pull, at: date(2026, 12, 21)),
            workout(pull, at: date(2026, 12, 22)),
            workout(legs, at: date(2026, 12, 24)),
        ]
        #expect(WeekProgress.completedPlanDayCount(workouts, weekContaining: tuesday, calendar: calendar) == 2)
    }

    @Test func adHocTicksDayButNotCount() {
        let thursday = date(2026, 12, 24)
        let workouts = [workout(nil, at: thursday)]
        #expect(WeekProgress.completedPlanDayCount(workouts, weekContaining: tuesday, calendar: calendar) == 0)
        #expect(WeekProgress.daysWithWorkouts(workouts, weekContaining: tuesday, calendar: calendar)
            == [calendar.startOfDay(for: thursday)])
    }

    @Test func sundayNightCountsInItsWeek() {
        let sundayLate = date(2026, 12, 27, hour: 23, minute: 30)
        let workouts = [workout(pull, at: sundayLate)]
        #expect(WeekProgress.completedPlanDayCount(workouts, weekContaining: tuesday, calendar: calendar) == 1)
        #expect(WeekProgress.daysWithWorkouts(workouts, weekContaining: tuesday, calendar: calendar)
            == [calendar.startOfDay(for: sundayLate)])
    }

    @Test func mondayStartsNewWeek() {
        let nextMonday = date(2026, 12, 28, hour: 0, minute: 5)
        let workouts = [workout(pull, at: nextMonday), workout(legs, at: date(2026, 12, 20))]
        // Sunday 20 Dec belongs to the week of 14 Dec, Monday 28 Dec to the next week: neither is in this one.
        #expect(WeekProgress.completedPlanDayCount(workouts, weekContaining: tuesday, calendar: calendar) == 0)
        #expect(WeekProgress.daysWithWorkouts(workouts, weekContaining: tuesday, calendar: calendar).isEmpty)
        #expect(WeekProgress.completedPlanDayCount(workouts, weekContaining: nextMonday, calendar: calendar) == 1)
    }

    @Test func unfinishedIgnored() {
        let workouts = [workout(pull, at: tuesday, finished: false)]
        #expect(WeekProgress.completedPlanDayCount(workouts, weekContaining: tuesday, calendar: calendar) == 0)
        #expect(WeekProgress.daysWithWorkouts(workouts, weekContaining: tuesday, calendar: calendar).isEmpty)
    }
}
