import SwiftUI
import WorkoutCore

/// "Plan changes" opened from the line on the Plan tab.
struct PlanChangesSheet: View {
    @Environment(\.dismiss) private var dismiss

    /// Only for previews.
    var previewStatus: MuseStatus?

    var body: some View {
        NavigationStack {
            PlanChangesView(previewStatus: previewStatus)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done", action: dismiss.callAsFunction)
                            .tint(Theme.bright)
                    }
                }
        }
        .tint(Theme.accent)
        // The app's error alert can't appear over a sheet, so the sheet shows its own.
        .workoutErrorAlert()
    }
}
