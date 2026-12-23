import Combine
import SwiftData
import SwiftUI
import WorkoutCore

/// Home: greeting, this week's strip, and a swipeable card per plan day.
struct PlanHomeView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    /// Unsorted; shown through `PlanImporter.inPlanOrder`, which a database sort can't match for names.
    @Query private var days: [PlanDay]
    @Query(filter: #Predicate<Workout> { $0.finishedAt != nil })
    private var finished: [Workout]
    @Environment(\.scenePhase) private var scenePhase
    @State private var blocked: BlockedWorkoutStart?
    /// "Today" for the week strip; refreshed at midnight and when the app comes back to the foreground.
    @State private var now = Date.now

    var body: some View {
        @Bindable var appState = appState
        NavigationStack(path: $appState.planPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PlanGreetingView()
                    // Undoing an import deletes workouts; the query can still list them for one update.
                    WeekStripView(planDayCount: days.count, workouts: finished.filter(\.isAlive), now: now)
                    Text("Workouts")
                        .font(.title2.bold())
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 12) {
                            ForEach(PlanImporter.inPlanOrder(days.filter(\.isAlive))) { day in
                                NavigationLink(value: day) {
                                    PlanDayCard(day: day)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .scrollTargetBehavior(.viewAligned)
                    .scrollIndicators(.hidden)
                }
                .padding()
            }
            .background(Theme.background)
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                now = .now
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { now = .now }
            }
            .resumeBarInset()
            .navigationDestination(for: PlanDay.self) { day in
                DayDetailView(day: day)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Import from Muse", systemImage: "square.and.arrow.down") {
                        appState.importRequest = ImportRequest()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Empty Workout", systemImage: "plus", action: startEmpty)
                }
            }
            .blockedWorkoutStartDialog($blocked)
        }
    }

    private func startEmpty() {
        blocked = WorkoutStarter(appState: appState, context: modelContext).start(.empty)
    }
}

#Preview {
    PlanHomeView()
        .modelContainer(PreviewPlan.container)
        .environment(AppState())
}
