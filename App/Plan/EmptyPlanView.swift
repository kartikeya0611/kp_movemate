import SwiftData
import SwiftUI
import WorkoutCore

/// Shown on the Plan home screen when the plan has no days: add one by hand, or import a plan from Muse.
struct EmptyPlanView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var appState = appState
        ContentUnavailableView {
            Label("No workout days", systemImage: "calendar.badge.plus")
        } description: {
            Text("Add a day yourself, or import a plan from Muse.")
        } actions: {
            Button("Add Day") {
                appState.isAddingFirstDay = true
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(Theme.onAccent)
            Button("Import from Muse") {
                appState.importRequest = ImportRequest()
            }
        }
        .tint(Theme.accent)
        .addDayAlert(isPresented: $appState.isAddingFirstDay)
        // In case the screen goes before SwiftUI has set it: nothing else would.
        .onDisappear { appState.isAddingFirstDay = false }
    }
}

#Preview {
    if let container = try? WorkoutStore.makeContainer(inMemory: true) {
        EmptyPlanView()
            .modelContainer(container)
            .environment(AppState())
    }
}
