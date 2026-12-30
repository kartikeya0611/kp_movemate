import SwiftUI
import WorkoutCore

/// The stats row under the title: live duration, volume and sets ticked / total.
struct WorkoutStatsHeader: View {
    let workout: Workout

    var body: some View {
        let counts = WorkoutSummary.setCounts(workout)
        HStack(alignment: .top) {
            stat("Duration") {
                if let finishedAt = workout.finishedAt {
                    Text(ElapsedText.text(from: workout.startedAt, to: finishedAt))
                } else {
                    TimelineView(.periodic(from: workout.startedAt, by: 1)) { context in
                        Text(ElapsedText.text(from: workout.startedAt, to: context.date))
                    }
                }
            }
            stat("Volume") {
                Text("\(WorkoutSummary.volumeKg(workout).formatted(.number.precision(.fractionLength(0)))) kg")
            }
            stat("Sets") {
                Text("\(counts.done) / \(counts.total)")
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        // It stays on screen while the list scrolls, so it may take only so much of it. The numbers shrink to fit.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private func stat(_ title: LocalizedStringKey, @ViewBuilder value: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
            value()
                .font(.title3.bold().monospacedDigit())
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
