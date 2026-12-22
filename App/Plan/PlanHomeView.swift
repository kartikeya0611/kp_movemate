import SwiftData
import SwiftUI
import WorkoutCore

/// Home: greeting, this week's strip, and a swipeable card per plan day.
struct PlanHomeView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \PlanDay.sortOrder) private var days: [PlanDay]
    @Query(filter: #Predicate<Workout> { $0.finishedAt == nil }, sort: \Workout.startedAt, order: .reverse)
    private var unfinished: [Workout]
    @Query(filter: #Predicate<Workout> { $0.finishedAt != nil })
    private var finished: [Workout]
    @Environment(\.scenePhase) private var scenePhase
    @State private var confirmingReplace = false
    /// "Today" for the week strip; refreshed at midnight and when the app comes back to the foreground.
    @State private var now = Date.now

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PlanGreetingView()
                    WeekStripView(planDayCount: days.count, workouts: finished, now: now)
                    Text("Workouts")
                        .font(.title2.bold())
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 12) {
                            ForEach(days) { day in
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
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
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
                    Button("Empty Workout", systemImage: "plus", action: startEmpty)
                }
            }
            .confirmationDialog(
                "\(unfinished.first?.title ?? "Another workout") is still in progress",
                isPresented: $confirmingReplace,
                titleVisibility: .visible,
                presenting: unfinished.first
            ) { current in
                Button("Resume \(current.title)") {
                    appState.presentedWorkout = current
                }
                Button("Discard it and start an empty workout", role: .destructive) {
                    discardAndStartEmpty(current)
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private func startEmpty() {
        do {
            appState.presentedWorkout = try WorkoutSession.startEmpty(at: .now, in: modelContext)
        } catch WorkoutSessionError.alreadyInProgress {
            confirmingReplace = true
        } catch {
            appState.report(error, while: "start an empty workout")
        }
    }

    private func discardAndStartEmpty(_ current: Workout) {
        appState.rest.skip()
        do {
            try WorkoutSession.discard(current, in: modelContext)
        } catch {
            appState.report(error, while: "discard the workout")
            return
        }
        startEmpty()
    }
}

#Preview {
    PlanHomeView()
        .modelContainer(PreviewPlan.container)
        .environment(AppState())
}
