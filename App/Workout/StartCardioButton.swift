import SwiftData
import SwiftUI
import WorkoutCore

/// "Start 15 min" below a cardio row: counts down from the minutes in that row.
struct StartCardioButton: View {
    @Environment(AppState.self) private var appState

    let set: WorkoutSet
    let focus: FocusState<SetFieldFocus?>.Binding

    var body: some View {
        // Deleted a moment ago: read nothing from it.
        if set.isAlive {
            button
        }
    }

    private var button: some View {
        let minutes = CardioCountdown.canStart(minutes: set.durationMinutes) ? set.durationMinutes : nil
        return Button(action: start) {
            Label(title(for: minutes), systemImage: "play.fill")
                .font(.headline.monospacedDigit())
                .foregroundStyle(minutes == nil ? Theme.secondaryText : Theme.accent)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Theme.control, in: .rect(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .disabled(minutes == nil)
        .accessibilityLabel(accessibilityLabel(for: minutes))
        .accessibilityHint(minutes == nil ? "Enter minutes first, 240 at most" : "")
        .accessibilityIdentifier("start-cardio")
    }

    private func title(for minutes: Double?) -> String {
        guard let minutes else { return String(localized: "Start") }
        return String(localized: "Start \(WorkoutSummary.formatWeight(minutes)) min")
    }

    private func accessibilityLabel(for minutes: Double?) -> String {
        guard let minutes else { return String(localized: "Start countdown") }
        return String(localized: "Start \(WorkoutSummary.formatWeight(minutes)) minute countdown")
    }

    private func start() {
        // Leaving the box saves what was typed; the row's value is already in the model.
        focus.wrappedValue = nil
        appState.cardio.start(set, at: .now)
    }
}

#Preview {
    @Previewable @FocusState var focus: SetFieldFocus?
    if let walk = PreviewPlan.startedWorkout().sets.first(where: { $0.exercise?.kind == .cardio }) {
        StartCardioButton(set: walk, focus: $focus)
            .padding()
            .background(Theme.surface)
            .modelContainer(PreviewPlan.container)
            .environment(AppState())
    }
}
