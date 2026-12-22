import SwiftUI
import WorkoutCore

/// Monday–Sunday strip with today ringed and progress toward this week's sessions.
struct WeekStripView: View {
    let planDayCount: Int
    // slice 2: count workouts finished this week.
    private let completedCount = 0

    var body: some View {
        let days = CalendarWeek.days(containing: .now)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                ForEach(days, id: \.self) { day in
                    WeekDayView(date: day, isToday: Calendar.current.isDateInToday(day))
                        .frame(maxWidth: .infinity)
                }
            }
            Text("\(completedCount) of \(planDayCount) completed this week")
                .font(.subheadline)
            HStack(spacing: 4) {
                ForEach(0..<planDayCount, id: \.self) { index in
                    Capsule()
                        .fill(index < completedCount ? Theme.lime : Color.white.opacity(0.2))
                        .frame(height: 3)
                }
            }
            .accessibilityHidden(true)
        }
        .padding()
        .background(Theme.cardGradient(sortOrder: 1), in: .rect(cornerRadius: 20))
    }
}
