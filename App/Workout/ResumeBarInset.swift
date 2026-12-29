import SwiftUI
import WorkoutCore

/// Pins the `ResumeBar` to the bottom of a screen while a workout is unfinished and its screen is closed.
struct ResumeBarInset: ViewModifier {
    @UnfinishedWorkout private var unfinished

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom) {
            if let workout = $unfinished {
                ResumeBar(workout: workout)
            }
        }
    }
}

extension View {
    /// Adds the Resume bar. Applied to the root screens of History and Progress, and to Plan while it has no days.
    /// Plan with days has it in `PlanBottomBar`. A plan day's screen has its own Start / Resume button instead (a
    /// second bar there would cover it).
    func resumeBarInset() -> some View {
        modifier(ResumeBarInset())
    }
}
