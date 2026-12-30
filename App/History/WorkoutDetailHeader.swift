import SwiftUI
import WorkoutCore

/// The top of a finished workout: the body from both sides with what it trained, then date, start, duration and volume,
/// two beside each other. With very large text the four go one below the other.
struct WorkoutDetailHeader: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let workout: Workout
    let now: Date

    var body: some View {
        // Deleted by an import's Undo a moment ago: SwiftUI may render this once more; read nothing from it.
        if workout.isAlive {
            VStack(alignment: .leading, spacing: 16) {
                bodies
                numbers
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var bodies: some View {
        // Read here, so that an edit redraws it. This page has one workout and is not drawn again while scrolling.
        let parts = TrainedParts.parts(in: [workout], targets: BodyLibrary.targets)
        // As in `DayDetailHeader`: the drawings have empty margins, which overlap and reach past their room.
        return HStack(spacing: -44) {
            BodyView(side: .front, lit: parts)
            BodyView(side: .back, lit: parts)
        }
        .frame(height: 230)
        .padding(.vertical, -10)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Trained \(Muscle.words(for: parts))")
        .accessibilityHidden(parts.isEmpty)
    }

    private var numbers: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return VStack(alignment: .leading, spacing: 12) {
            layout {
                stat("Date", HistoryFormat.date(workout.startedAt, now: now))
                stat("Start", workout.startedAt.formatted(date: .omitted, time: .shortened))
            }
            layout {
                stat("Duration", HistoryFormat.duration(workout))
                stat("Volume", HistoryFormat.volume(workout))
            }
        }
    }

    private func stat(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
            Text(value)
                .font(.title2.bold().monospacedDigit())
                .foregroundStyle(Theme.bright)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
