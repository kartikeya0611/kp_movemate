import SwiftData
import SwiftUI
import WorkoutCore

/// Sticky "Start Workout" button on a plan day. Shows "Resume" when this day's workout is in progress.
/// If another workout is unfinished, asks whether to resume it or discard it and start this day.
struct StartWorkoutBar: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<Workout> { $0.finishedAt == nil }, sort: \Workout.startedAt, order: .reverse)
    private var unfinished: [Workout]
    @State private var confirmingReplace = false

    let day: PlanDay

    var body: some View {
        let current = unfinished.first
        let resumesThisDay = current != nil && current?.planDay == day
        Button(resumesThisDay ? "Resume" : "Start Workout", systemImage: resumesThisDay ? "play.fill" : "timer") {
            if resumesThisDay, let current {
                appState.presentedWorkout = current
            } else {
                start()
            }
        }
        .font(.headline)
        .frame(maxWidth: .infinity, minHeight: 50)
        .background(Theme.lime, in: .rect(cornerRadius: 16))
        .foregroundStyle(.black)
        .buttonStyle(.plain)
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Theme.background.opacity(0.95))
        .confirmationDialog(
            "\(current?.title ?? "Another workout") is still in progress",
            isPresented: $confirmingReplace,
            titleVisibility: .visible,
            presenting: current
        ) { current in
            Button("Resume \(current.title)") {
                appState.presentedWorkout = current
            }
            Button("Discard it and start \(day.name)", role: .destructive) {
                discardAndStart(current)
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func start() {
        do {
            appState.presentedWorkout = try WorkoutSession.start(day: day, at: .now, in: modelContext)
        } catch WorkoutSessionError.alreadyInProgress {
            confirmingReplace = true
        } catch {
            appState.report(error, while: "start the workout")
        }
    }

    private func discardAndStart(_ current: Workout) {
        appState.rest.skip()
        do {
            try WorkoutSession.discard(current, in: modelContext)
        } catch {
            appState.report(error, while: "discard the workout")
            return
        }
        start()
    }
}
