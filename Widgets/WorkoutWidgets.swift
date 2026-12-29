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
                    if context.state.canSkip, !context.isStale {
                        SkipRestButton()
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    CardMessage(card: context.state)
                        // Keeps the last line clear of the island's round corners.
                        .padding(.horizontal, 14)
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
            .foregroundStyle(Theme.accent)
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

#Preview("Rest over", as: .content, using: WorkoutCardAttributes(workoutID: UUID())) {
    WorkoutCardWidget()
} contentStates: {
    WorkoutCard(message: .next(values: "50 kg × 10", label: "Set 3 · Lat Pulldown"), rest: nil, heading: "Rest over")
}

#Preview("Rest over, all done", as: .content, using: WorkoutCardAttributes(workoutID: UUID())) {
    WorkoutCardWidget()
} contentStates: {
    WorkoutCard(message: .allDone, rest: nil, heading: "Rest over")
}

#Preview("Walking", as: .content, using: WorkoutCardAttributes(workoutID: UUID())) {
    WorkoutCardWidget()
} contentStates: {
    WorkoutCard(message: .next(values: "Treadmill Walk", label: "15 min · 5.5 km/h · 2%"),
                rest: .init(startedAt: .now, endsAt: .now.addingTimeInterval(872)), isCardio: true)
    WorkoutCard(message: .next(values: "Treadmill Walk", label: "90 min · 5.5 km/h · 2%"),
                rest: .init(startedAt: .now, endsAt: .now.addingTimeInterval(3730)), isCardio: true)
}

#Preview("Long rest", as: .content, using: WorkoutCardAttributes(workoutID: UUID())) {
    WorkoutCardWidget()
} contentStates: {
    WorkoutCard(message: .next(values: "50 kg × 10", label: "Set 3 · Lat Pulldown"),
                rest: .init(startedAt: .now, endsAt: .now.addingTimeInterval(872)))
    WorkoutCard(message: .next(values: "50 kg × 10", label: "Set 3 · Lat Pulldown"),
                rest: .init(startedAt: .now, endsAt: .now.addingTimeInterval(3730)))
}

#Preview("Walk done", as: .content, using: WorkoutCardAttributes(workoutID: UUID())) {
    WorkoutCardWidget()
} contentStates: {
    WorkoutCard(message: .next(values: "15 min", label: "Treadmill Walk"), rest: nil,
                isCardio: true, heading: "Walk done")
}
