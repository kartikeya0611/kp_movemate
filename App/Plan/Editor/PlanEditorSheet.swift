import SwiftData
import SwiftUI
import WorkoutCore

/// Changes the plan by hand. Every change saves straight away, so there is only Done, no Cancel.
struct PlanEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let target: PlanEditorTarget

    var body: some View {
        NavigationStack {
            content
                .modifier(WaitingFileBanner())
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done", action: dismiss.callAsFunction)
                            .tint(Theme.bright)
                    }
                }
                .navigationDestination(for: PlanDay.self) { day in
                    DayEditorView(day: day)
                        .modifier(WaitingFileBanner())
                }
                .navigationDestination(for: PlanExercise.self) { item in
                    PlanExerciseEditorView(item: item)
                        .modifier(WaitingFileBanner())
                }
        }
        .tint(Theme.accent)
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

/// Says at the top of an editor screen that a Muse file is waiting. Each screen in the sheet needs its own:
/// a bar on the first screen doesn't carry over to the screens pushed on top of it.
private struct WaitingFileBanner: ViewModifier {
    @Environment(AppState.self) private var appState

    func body(content: Content) -> some View {
        content.safeAreaBar(edge: .top) {
            if appState.pendingImportData != nil {
                PendingImportBanner(message: "Muse file ready to import — close the editor to review it")
            }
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
