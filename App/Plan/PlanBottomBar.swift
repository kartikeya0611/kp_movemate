import SwiftData
import SwiftUI
import WorkoutCore

/// Pinned above the tab bar on the Plan tab: the button that starts the next day, the Resume bar while a workout is
/// unfinished, or both when that workout isn't the next day's. Never two orange buttons.
struct PlanBottomBar: View {
    @Environment(AppState.self) private var appState
    @Query(filter: #Predicate<Workout> { $0.finishedAt == nil }, sort: \Workout.startedAt, order: .reverse)
    private var unfinished: [Workout]

    /// Nil when every day is done this week.
    let next: PlanDay?

    var body: some View {
        let current = unfinished.first { $0.isAlive }
        VStack(spacing: 2) {
            // Its clock stands still while the workout's own screen is open.
            if let current, appState.presentedWorkout == nil {
                ResumeBar(workout: current)
            }
            if let next, current == nil || current?.planDay != next {
                StartWorkoutButton(day: next, isProminent: current == nil)
                    .padding(.horizontal)
            }
        }
        .padding(.vertical, 8)
        // What scrolls away doesn't show between the button and the tab bar.
        .background {
            Theme.background
                .ignoresSafeArea(edges: .bottom)
        }
    }
}
