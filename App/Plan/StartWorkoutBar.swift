import SwiftData
import SwiftUI
import WorkoutCore

/// Sticky "Start Workout" button on a plan day. Shows "Resume" when this day's workout is in progress.
/// If another workout is unfinished, asks whether to resume it, or finish or discard it and start this day.
struct StartWorkoutBar: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<Workout> { $0.finishedAt == nil }, sort: \Workout.startedAt, order: .reverse)
    private var unfinished: [Workout]
    @State private var blocked: BlockedWorkoutStart?

    let day: PlanDay

    var body: some View {
        // The day may have been removed by a plan import a moment ago; read nothing from it then.
        if day.isAlive {
            content
        }
    }

    @ViewBuilder private var content: some View {
        let current = unfinished.first
        let resumesThisDay = current != nil && current?.planDay == day
        Button(resumesThisDay ? "Resume" : "Start Workout", systemImage: resumesThisDay ? "play.fill" : "timer") {
            if resumesThisDay, let current {
                appState.presentedWorkout = current
            } else {
                blocked = WorkoutStarter(appState: appState, context: modelContext).start(.day(day))
            }
        }
        .font(.headline)
        .frame(maxWidth: .infinity, minHeight: 50)
        .background(Theme.accent, in: .rect(cornerRadius: 16))
        .foregroundStyle(Theme.onAccent)
        .buttonStyle(.plain)
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Theme.background.opacity(0.95))
        .blockedWorkoutStartDialog($blocked)
    }
}
