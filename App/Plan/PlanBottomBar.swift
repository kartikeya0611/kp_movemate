import SwiftUI
import WorkoutCore

/// Pinned above the tab bar on the Plan tab: the button that starts the next day, the Resume bar while a workout is
/// unfinished, or both when that workout isn't the next day's. Never two orange buttons.
struct PlanBottomBar: View {
    @UnfinishedWorkout private var current

    /// Nil when every day is done this week.
    let next: PlanDay?

    var body: some View {
        let resumable = $current
        // The running day isn't offered a second time.
        let startDay = current != nil && current?.planDay == next ? nil : next
        // Nothing to show takes no room, so there is no empty strip above the tab bar.
        if resumable != nil || startDay != nil {
            VStack(spacing: 2) {
                if let resumable {
                    ResumeBar(workout: resumable)
                }
                if let startDay {
                    StartWorkoutButton(day: startDay, isProminent: current == nil)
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
}
