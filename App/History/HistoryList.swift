import SwiftData
import SwiftUI
import WorkoutCore

/// The cards of the History tab. Fetches at most `limit` finished workouts; when the last one
/// appears and the page was full, `loadMore` asks the parent for a bigger limit.
struct HistoryList: View {
    @Query private var workouts: [Workout]
    private let limit: Int
    private let now: Date
    private let loadMore: () -> Void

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
                LazyVStack(spacing: 12) {
                    // A workout deleted a moment ago can still be in the query's results for one update.
                    ForEach(workouts.filter(\.isAlive)) { workout in
                        NavigationLink(value: HistoryRoute.workout(workout)) {
                            HistoryCard(workout: workout, now: now)
                        }
                        .buttonStyle(.plain)
                        .onAppear {
                            if workout == workouts.last, workouts.count == limit {
                                loadMore()
                            }
                        }
                    }
                }
                .padding()
            }
        }
    }
}
