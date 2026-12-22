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
    @State private var confirmingReplace = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PlanGreetingView()
                    WeekStripView(planDayCount: days.count)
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
