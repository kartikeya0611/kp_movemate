import SwiftUI
import WorkoutCore

/// Monday to Sunday: an orange tick under each date with a finished workout, a dot under today.
/// All of it is one button that opens the calendar.
struct WeekRow: View {
    let now: Date
    /// The days (at start of day) with a finished workout.
    let workoutDates: Set<Date>

    var body: some View {
        let dates = CalendarWeek.days(containing: now)
        NavigationLink(value: PlanRoute.calendar) {
            HStack(spacing: 0) {
                ForEach(dates, id: \.self) { date in
                    WeekRowDay(
                        date: date,
                        isToday: Calendar.current.isDate(date, inSameDayAs: now),
                        hasWorkout: workoutDates.contains(date)
                    )
                    .frame(maxWidth: .infinity)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // Seven columns share the screen width, so they stop growing before the accessibility sizes.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel(spokenLabel(dates))
        .accessibilityHint("Opens the calendar")
        .accessibilityIdentifier("week-row")
    }

    /// "This week, workouts on Monday 12, Wednesday 14".
    private func spokenLabel(_ dates: [Date]) -> String {
        let done = dates.filter(workoutDates.contains).map {
            "\($0.formatted(.dateTime.weekday(.wide))) \($0.formatted(.dateTime.day()))"
        }
        guard !done.isEmpty else { return String(localized: "This week, no workouts yet") }
        return String(localized: "This week, workouts on \(done.joined(separator: ", "))")
    }
}

private struct WeekRowDay: View {
    let date: Date
    let isToday: Bool
    let hasWorkout: Bool

    @ScaledMetric private var markSize = 18

    var body: some View {
        VStack(spacing: 3) {
            Text(date, format: .dateTime.weekday(.narrow))
                .font(.footnote.weight(.semibold))
            Text(date, format: .dateTime.day())
                .font(.headline.bold().monospacedDigit())
            mark
                .frame(width: markSize, height: markSize)
                .padding(.top, 2)
        }
        .foregroundStyle(isToday || hasWorkout ? Theme.bright : Theme.secondaryText)
    }

    @ViewBuilder private var mark: some View {
        if hasWorkout {
            Image(systemName: "checkmark")
                .font(.system(size: markSize * 0.55, weight: .heavy))
                .foregroundStyle(Theme.onAccent)
                .frame(width: markSize, height: markSize)
                .background(Theme.accent, in: .circle)
                .overlay {
                    // Outside the orange, as in the calendar, so today shows too.
                    if isToday {
                        Circle()
                            .strokeBorder(Theme.bright, lineWidth: 1.5)
                            .padding(-3)
                    }
                }
        } else if isToday {
            Circle()
                .fill(Theme.bright)
                .frame(width: markSize / 3, height: markSize / 3)
        } else {
            Color.clear
        }
    }
}

#Preview("Some done, none, today done") {
    let monday = CalendarWeek.interval(containing: .now).start
    VStack(spacing: 32) {
        WeekRow(now: monday.addingTimeInterval(3 * 86_400), workoutDates: [monday, monday.addingTimeInterval(2 * 86_400)])
        WeekRow(now: monday, workoutDates: [])
        WeekRow(now: monday, workoutDates: [monday])
    }
    .padding()
    .background(Theme.background)
}
