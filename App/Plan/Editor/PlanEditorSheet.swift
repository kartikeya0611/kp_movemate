import SwiftData
import SwiftUI
import WorkoutCore

/// Changes the plan by hand. Every change saves straight away, so there is only Done, no Cancel.
struct PlanEditorSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    let target: PlanEditorTarget

    var body: some View {
        NavigationStack {
            content
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done", action: dismiss.callAsFunction)
                    }
                }
                .safeAreaBar(edge: .top) {
                    if appState.pendingImportData != nil {
                        PendingImportBanner(message: "Muse file ready to import — close the editor to review it")
                    }
                }
                .navigationDestination(for: PlanDay.self) { day in
                    DayEditorView(day: day)
                }
                .navigationDestination(for: PlanExercise.self) { item in
                    PlanExerciseEditorView(item: item)
                }
        }
        .tint(Theme.lime)
        // The app's error alert can't appear over a sheet, so the sheet shows its own.
        .workoutErrorAlert()
    }

    @ViewBuilder private var content: some View {
        switch target {
        case .plan:
            PlanDaysEditorView()
        case .day(let day):
            DayEditorView(day: day)
        }
    }
}

#Preview("One day") {
    PlanEditorSheet(target: .day(PreviewPlan.day(named: "Pull")))
        .modelContainer(PreviewPlan.container)
        .environment(AppState())
}

#Preview("Whole plan") {
    PlanEditorSheet(target: .plan)
        .modelContainer(PreviewPlan.container)
        .environment(AppState())
}
