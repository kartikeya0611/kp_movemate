import SwiftData
import SwiftUI
import WorkoutCore

/// Shown on the Plan home screen when the plan has no days: add one by hand, or import a plan from Muse.
struct EmptyPlanView: View {
    @Environment(AppState.self) private var appState
    @State private var addingDay = false

    var body: some View {
        ContentUnavailableView {
            Label("No workout days", systemImage: "calendar.badge.plus")
        } description: {
            Text("Add a day yourself, or import a plan from Muse.")
        } actions: {
            Button("Add Day") {
                addingDay = true
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(.black)
            Button("Import from Muse") {
                appState.importRequest = ImportRequest()
            }
        }
        .tint(Theme.lime)
        .addDayAlert(isPresented: $addingDay)
    }
}

#Preview {
    if let container = try? WorkoutStore.makeContainer(inMemory: true) {
        EmptyPlanView()
            .modelContainer(container)
            .environment(AppState())
    }
}
