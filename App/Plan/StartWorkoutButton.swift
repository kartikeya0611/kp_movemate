import SwiftData
import SwiftUI
import WorkoutCore

/// "Start Legs", with the minutes it takes. Says "Resume" when this day's workout is unfinished.
/// If another workout is unfinished, asks whether to resume it, or finish or discard it and start this day.
struct StartWorkoutButton: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query(filter: #Predicate<Workout> { $0.finishedAt == nil }, sort: \Workout.startedAt, order: .reverse)
    private var unfinished: [Workout]
    @State private var blocked: BlockedWorkoutStart?

    let day: PlanDay
    /// Orange; otherwise grey, for a screen that already has an orange button.
    var isProminent = true

    var body: some View {
        // The day may have been removed by a plan import a moment ago; read nothing from it then.
        if day.isAlive {
            content
        }
    }

    @ViewBuilder private var content: some View {
        let current = unfinished.first { $0.isAlive }
        let resumesThisDay = current != nil && current?.planDay == day
        let title = resumesThisDay ? String(localized: "Resume") : String(localized: "Start \(day.name)")
        // A day without exercises takes no time worth naming.
        let minutes = resumesThisDay ? 0 : PlanSummary.estimatedMinutes(for: day)
        Button {
            if resumesThisDay, let current {
                appState.presentedWorkout = current
            } else {
                blocked = WorkoutStarter(appState: appState, context: modelContext).start(.day(day))
            }
        } label: {
            label(title, minutes: minutes)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(minutes > 0 ? "\(minutes) minutes" : "")
        .blockedWorkoutStartDialog($blocked)
    }

    private func label(_ title: String, minutes: Int) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Text(title)
                .font(.title3.bold())
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: minutes > 0 ? .leading : .center)
            if minutes > 0 {
                Text("\(minutes) min")
                    .font(.headline.monospacedDigit())
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .frame(minHeight: 54)
        .foregroundStyle(isProminent ? Theme.onAccent : Theme.bright)
        .background(isProminent ? Theme.accent : Theme.control, in: .rect(cornerRadius: 16))
        .contentShape(.rect(cornerRadius: 16))
    }
}

#Preview {
    VStack {
        StartWorkoutButton(day: PreviewPlan.day(named: "Legs"))
        StartWorkoutButton(day: PreviewPlan.day(named: "Delts + Arms"), isProminent: false)
    }
    .padding()
    .background(Theme.background)
    .modelContainer(PreviewPlan.container)
    .environment(AppState())
}
