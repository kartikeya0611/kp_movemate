import ActivityKit
import SwiftUI
import WidgetKit
import WorkoutCore

@main
struct WorkoutWidgets: WidgetBundle {
    var body: some Widget {
        WorkoutCardWidget()
    }
}

/// The card on the Lock Screen and, as `.small`, in the Smart Stack of a paired Watch.
struct WorkoutCardWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutCardAttributes.self) { context in
            WorkoutCardView(card: context.state, isStale: context.isStale)
                .activityBackgroundTint(Theme.background)
                .activitySystemActionForegroundColor(.white)
                .widgetURL(WorkoutCardLink.url)
        } dynamicIsland: { context in
            // Required by the system. The iPhone 13 has no Dynamic Island.
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    if let rest = context.state.rest {
                        RestCountdown(rest: rest)
                            .font(.title.bold().monospacedDigit())
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if context.state.rest != nil, !context.isStale {
                        SkipRestButton()
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    CardMessage(card: context.state)
                }
            } compactLeading: {
                RestSymbol()
            } compactTrailing: {
                if let rest = context.state.rest {
                    RestCountdown(rest: rest)
                        .font(.body.monospacedDigit())
                        // The countdown takes all the width it gets, which would stretch the island.
                        .frame(width: 48)
                }
            } minimal: {
                RestSymbol()
            }
            .widgetURL(WorkoutCardLink.url)
        }
        .supplementalActivityFamilies([.small])
    }
}

private struct RestSymbol: View {
    var body: some View {
        Image(systemName: "timer")
            .foregroundStyle(Theme.lime)
            .accessibilityLabel("Workout")
    }
}

// MARK: - Previews (made-up numbers)

#Preview("Resting", as: .content, using: WorkoutCardAttributes(workoutID: UUID())) {
    WorkoutCardWidget()
} contentStates: {
    WorkoutCard(message: .next(values: "50 kg × 10", label: "Set 3 · Lat Pulldown"),
                rest: .init(startedAt: .now, endsAt: .now.addingTimeInterval(84)))
}

#Preview("Between rests", as: .content, using: WorkoutCardAttributes(workoutID: UUID())) {
    WorkoutCardWidget()
} contentStates: {
    WorkoutCard(message: .next(values: "50 kg × 10", label: "Set 3 · Lat Pulldown"), rest: nil)
}

#Preview("All done", as: .content, using: WorkoutCardAttributes(workoutID: UUID())) {
    WorkoutCardWidget()
} contentStates: {
    WorkoutCard(message: .allDone, rest: nil)
}
