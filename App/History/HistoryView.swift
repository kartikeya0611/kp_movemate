import SwiftData
import SwiftUI
import WorkoutCore

/// The History tab: finished workouts, newest first, loaded 20 at a time as you scroll.
/// Tapping a card opens its detail; Finish on the active workout opens the new workout here.
struct HistoryView: View {
    @Environment(AppState.self) private var appState
    /// How many workouts the list fetches; grows by 20 when the last card scrolls into view.
    @State private var limit = 20
    @State private var path: [Workout] = []

    var body: some View {
        @Bindable var appState = appState
        NavigationStack(path: $path) {
            HistoryList(limit: limit) { limit += 20 }
                .background(Theme.background)
                .navigationTitle("History")
                .resumeBarInset()
                .navigationDestination(for: Workout.self) { workout in
                    WorkoutDetailView(workout: workout)
                }
        }
        .sheet(item: $appState.editingWorkout, onDismiss: appState.openPendingImportIfAny) { workout in
            ActiveWorkoutView(workout: workout, mode: .edit)
                .environment(appState)
        }
        .onChange(of: appState.historyFocus, initial: true) {
            openFocusedWorkout()
        }
    }

    /// Shows the workout Finish just saved, on top of the list.
    private func openFocusedWorkout() {
        guard let workout = appState.historyFocus else { return }
        appState.historyFocus = nil
        path = [workout]
    }
}

#Preview {
    HistoryView()
        .modelContainer(PreviewPlan.container)
        .environment(AppState())
        .task { _ = PreviewPlan.finishedWorkout() }
}
