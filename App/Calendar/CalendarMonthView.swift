import SwiftData
import SwiftUI
import WorkoutCore

/// One month: the weekday letters, the grid, then the selected day and its workouts. Fetches that month only.
struct CalendarMonthView: View {
    let month: CalendarMonth
    let now: Date
    /// The day tapped last, if any. Without one, or when it has no workout any more, the latest day with one shows.
    @Binding var selected: Date?
    let open: (Workout) -> Void

    @Query private var workouts: [Workout]

    init(month: CalendarMonth, now: Date, selected: Binding<Date?>, open: @escaping (Workout) -> Void) {
        self.month = month
        self.now = now
        _selected = selected
        self.open = open
        let interval = month.interval()
        let start = interval.start
        let end = interval.end
        _workouts = Query(filter: #Predicate<Workout> {
            $0.finishedAt != nil && $0.startedAt >= start && $0.startedAt < end
        })
    }

    var body: some View {
        let byDay = CalendarDays.byDay(workouts)
        let shown = selected.flatMap { byDay[$0] == nil ? nil : $0 } ?? byDay.keys.max()
        VStack(spacing: 4) {
            weekdayLetters
            ForEach(month.weeks(), id: \.self) { week in
                HStack(alignment: .top, spacing: 0) {
                    ForEach(week.indices, id: \.self) { index in
                        if let date = week[index] {
                            cell(date, workouts: byDay[date] ?? [], isSelected: date == shown)
                        } else {
                            Color.clear
                                .frame(maxWidth: .infinity, maxHeight: 1)
                        }
                    }
                }
            }
        }
        if let shown {
            Text(shown, format: .dateTime.weekday(.wide).day())
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 8)
            VStack(spacing: 12) {
                ForEach(byDay[shown] ?? []) { workout in
                    CalendarWorkoutRow(workout: workout) { open(workout) }
                }
            }
        }
    }

    /// Monday first, like the grid. VoiceOver skips them: each day says its weekday.
    private var weekdayLetters: some View {
        let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols
        let letters = Array(symbols.dropFirst()) + Array(symbols.prefix(1))
        return HStack(spacing: 0) {
            ForEach(letters.indices, id: \.self) { index in
                Text(letters[index])
                    .font(.caption.bold())
                    .foregroundStyle(Theme.secondaryText)
                    .frame(maxWidth: .infinity)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityHidden(true)
    }

    private func cell(_ date: Date, workouts: [Workout], isSelected: Bool) -> some View {
        CalendarDayCell(
            date: date,
            titles: workouts.map(\.title),
            isToday: Calendar.current.isDate(date, inSameDayAs: now),
            isFuture: date > now,
            isSelected: isSelected
        ) {
            selected = date
        }
    }
}
