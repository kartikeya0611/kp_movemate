import SwiftUI
import WorkoutCore

/// The Start button of a plan day's screen, pinned to its bottom.
struct StartWorkoutBar: View {
    let day: PlanDay

    var body: some View {
        StartWorkoutButton(day: day)
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(Theme.background.opacity(0.95))
    }
}
