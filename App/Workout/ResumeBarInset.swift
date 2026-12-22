import SwiftData
import SwiftUI
import WorkoutCore

/// Pins the `ResumeBar` to the bottom of a screen while a workout is unfinished and its screen is closed.
struct ResumeBarInset: ViewModifier {
    @Environment(AppState.self) private var appState
    @Query(filter: #Predicate<Workout> { $0.finishedAt == nil }, sort: \Workout.startedAt, order: .reverse)
    private var unfinished: [Workout]

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom) {
            if let workout = unfinished.first, appState.presentedWorkout == nil {
                ResumeBar(workout: workout)
            }
        }
    }
}

extension View {
    /// Adds the Resume bar. Applied to each tab's root screen; a plan day's detail has its own
    /// Start / Resume button instead (a second bar there would cover it).
    func resumeBarInset() -> some View {
        modifier(ResumeBarInset())
    }
}
