import SwiftUI
import WorkoutCore

/// Orange bar above the tab bar while a workout is unfinished: "Pull · 18:42 — Resume".
struct ResumeBar: View {
    @Environment(AppState.self) private var appState
    let workout: Workout

    var body: some View {
        Button {
            appState.presentedWorkout = workout
        } label: {
            TimelineView(.periodic(from: workout.startedAt, by: 1)) { context in
                Text("\(workout.title) · \(ElapsedText.text(from: workout.startedAt, to: context.date)) — Resume")
                    .font(.headline.monospacedDigit())
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.onAccent)
        .background(Theme.accent, in: .rect(cornerRadius: 14))
        .padding(.horizontal)
        .padding(.bottom, 6)
        .accessibilityIdentifier("resume-bar")
    }
}
