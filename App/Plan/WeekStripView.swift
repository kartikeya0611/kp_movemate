import SwiftUI
import WorkoutCore

/// Monday–Sunday strip with today ringed and progress toward this week's sessions.
struct WeekStripView: View {
    let planDayCount: Int
    /// Finished workouts (plan days and ad hoc); the strip picks out this week's.
    let workouts: [Workout]
    /// The current moment, owned by the home screen so it can refresh at midnight.
    let now: Date

    var body: some View {
        let days = CalendarWeek.days(containing: now)
        let daysWithWorkouts = WeekProgress.daysWithWorkouts(workouts, weekContaining: now)
        let completedCount = min(WeekProgress.completedPlanDayCount(workouts, weekContaining: now), planDayCount)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                ForEach(days, id: \.self) { day in
                    WeekDayView(
                        date: day,
                        isToday: Calendar.current.isDate(day, inSameDayAs: now),
                        hasWorkout: daysWithWorkouts.contains(Calendar.current.startOfDay(for: day))
                    )
                        .frame(maxWidth: .infinity)
                }
            }
            Text("\(completedCount) of \(planDayCount) completed this week")
                .font(.subheadline)
            HStack(spacing: 4) {
                ForEach(0..<planDayCount, id: \.self) { index in
                    Capsule()
                        .fill(index < completedCount ? Theme.accent : Color.white.opacity(0.2))
                        .frame(height: 3)
                }
            }
            .accessibilityHidden(true)
        }
        .padding()
        .background(Theme.cardGradient(sortOrder: 1), in: .rect(cornerRadius: 20))
    }
}
