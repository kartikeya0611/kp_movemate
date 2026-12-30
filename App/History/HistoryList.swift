import SwiftData
import SwiftUI
import WorkoutCore

/// The cards of the History tab, each month under its name. Fetches at most `limit` finished workouts; when the last
/// one appears and the page was full, `loadMore` asks the parent for a bigger limit.
struct HistoryList: View {
    @Query private var workouts: [Workout]
    private let limit: Int
    private let now: Date
    private let loadMore: () -> Void
    @State private var trained = TrainedPartsCache()

    init(limit: Int, now: Date, loadMore: @escaping () -> Void) {
        var descriptor = FetchDescriptor<Workout>(
            predicate: #Predicate { $0.finishedAt != nil },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        descriptor.fetchLimit = limit
        _workouts = Query(descriptor)
        self.limit = limit
        self.now = now
        self.loadMore = loadMore
    }

    var body: some View {
        if workouts.isEmpty {
            ContentUnavailableView(
                "No Workouts Yet",
                systemImage: "clock.arrow.circlepath",
                description: Text("Finished workouts appear here.")
            )
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    let months = months
                    ForEach(months) { month in
                        Section {
                            ForEach(month.workouts) { workout in
                                card(workout)
                            }
                        } header: {
                            Text(HistoryFormat.month(month.id, now: now))
                                .font(.title3.bold())
                                .foregroundStyle(Theme.bright)
                                .padding(.top, month.id == months.first?.id ? 0 : 8)
                                .accessibilityAddTraits(.isHeader)
                        }
                    }
                }
                .padding()
            }
            // The rule of the Progress screens: after a save, once it has returned, and when the list is shown again
            // (an edit, an import and its Undo happen elsewhere). A running workout covers the list, so its sets
            // cost nothing here.
            .refreshingProgress { trained = TrainedPartsCache() }
        }
    }

    /// The workouts of one month.
    private struct Month: Identifiable {
        /// The month's first moment.
        let id: Date
        var workouts: [Workout]
    }

    /// Newest first, as the query gives them.
    private var months: [Month] {
        var months: [Month] = []
        // A workout deleted a moment ago can still be in the query's results for one update.
        for workout in workouts where workout.isAlive {
            let start = Calendar.current.dateInterval(of: .month, for: workout.startedAt)?.start ?? workout.startedAt
            if months.last?.id == start {
                months[months.count - 1].workouts.append(workout)
            } else {
                months.append(Month(id: start, workouts: [workout]))
            }
        }
        return months
    }

    private func card(_ workout: Workout) -> some View {
        NavigationLink(value: HistoryRoute.workout(workout)) {
            HistoryCard(workout: workout, now: now, trained: trained)
        }
        .buttonStyle(.plain)
        .onAppear {
            if workout == workouts.last, workouts.count == limit {
                loadMore()
            }
        }
    }
}
