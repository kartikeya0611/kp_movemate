import Combine
import SwiftData
import SwiftUI
import WorkoutCore

/// The calendar: one month at a time, from the month of the first workout to the current one, with the selected
/// day's workouts under it. `open` shows a workout in the tab the calendar is in.
struct CalendarView: View {
    let open: (Workout) -> Void

    /// The first workout ever finished, or nothing.
    @Query private var oldest: [Workout]
    @State private var month = CalendarMonth(containing: .now)
    /// The day tapped last; nil until then, which shows the month's latest day with a workout.
    @State private var selected: Date?
    @Environment(\.scenePhase) private var scenePhase
    /// "Today"; refreshed at midnight and when the app comes back to the foreground.
    @State private var now = Date.now

    init(open: @escaping (Workout) -> Void) {
        self.open = open
        var first = FetchDescriptor<Workout>(
            predicate: #Predicate { $0.finishedAt != nil },
            sortBy: [SortDescriptor(\.startedAt)]
        )
        first.fetchLimit = 1
        _oldest = Query(first)
    }

    var body: some View {
        let current = CalendarMonth(containing: now)
        // A workout deleted a moment ago can still be in the query's results for one update.
        let first = oldest.first { $0.isAlive }.map { CalendarMonth(containing: $0.startedAt) }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header(canGoBack: month.start > (first ?? current).start, canGoForward: month.start < current.start)
                CalendarMonthView(month: month, now: now, selected: $selected, open: open)
                if first == nil {
                    Text("Finished workouts appear here.")
                        .foregroundStyle(Theme.secondaryText)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle("Calendar")
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            now = .now
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { now = .now }
        }
    }

    /// "October 2026" between the buttons for the months on both sides.
    private func header(canGoBack: Bool, canGoForward: Bool) -> some View {
        HStack {
            monthButton("Previous month", systemImage: "chevron.left", months: -1)
                .disabled(!canGoBack)
            Text(month.start, format: .dateTime.month(.wide).year())
                .font(.title2.bold())
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            monthButton("Next month", systemImage: "chevron.right", months: 1)
                .disabled(!canGoForward)
        }
    }

    private func monthButton(_ title: LocalizedStringKey, systemImage: String, months: Int) -> some View {
        Button {
            month = month.adding(months: months)
            selected = nil
        } label: {
            Label(title, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .font(.headline)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.bright)
    }
}

#Preview {
    NavigationStack {
        CalendarView { _ in }
    }
    .modelContainer(PreviewPlan.container)
    .environment(AppState())
    .task { _ = PreviewPlan.finishedWorkout() }
}
