import SwiftUI
import WorkoutCore

/// One finished workout in the History list: a small body with what it trained, the title, a "MoveMate" tag for
/// imported Muse sessions, the date, duration and volume, then each exercise with its best set in a column of its own.
/// The month is written above the cards, so the date is only the day. With very large text everything stacks.
struct HistoryCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let workout: Workout
    let now: Date
    let trained: TrainedPartsCache

    var body: some View {
        // Undoing an import deletes workouts while the History tab still holds their cards; read nothing from a deleted one.
        if workout.isAlive {
            content
        }
    }

    private var content: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return layout {
            picture
                // The drawing has empty margins at its sides, which reach into the space around it.
                .padding(.horizontal, -8)
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    heading
                    totals
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                }
                exercises
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .multilineTextAlignment(.leading)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: .rect(cornerRadius: 16))
        .contentShape(.rect(cornerRadius: 16))
    }

    /// Duration and volume on one line, or one below the other with very large text.
    @ViewBuilder
    private var totals: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 0) {
                Text(HistoryFormat.duration(workout))
                Text(HistoryFormat.volume(workout))
            }
        } else {
            Text("\(HistoryFormat.duration(workout)) · \(HistoryFormat.volume(workout))")
        }
    }

    /// The trained muscles; for cardio and for muscles that aren't known, the equipment icon instead.
    @ViewBuilder
    private var picture: some View {
        let size = CGSize(width: 64, height: 108)
        let parts = trained.parts(of: workout)
        if !parts.isEmpty, BodyLibrary.drawing != nil {
            BodyThumbnail(parts: parts, side: BodyCrop.side(for: parts), crop: .whole, size: size)
        } else {
            Image(systemName: symbol)
                // A fixed size, as the room is: larger text must not push the icon to the card's edge.
                .font(.system(size: 28))
                .foregroundStyle(Theme.secondaryText)
                .frame(width: size.width, height: size.height)
                .accessibilityHidden(true)
        }
    }

    private var symbol: String {
        let exercises = workout.sortedExercises.compactMap { $0.isAlive ? $0.exercise : nil }.filter(\.isAlive)
        // A walk before the weights doesn't make it a walk.
        let exercise = exercises.first { $0.kind != .cardio } ?? exercises.first
        return EquipmentSymbol.name(for: exercise?.equipment ?? "")
    }

    @ViewBuilder
    private var heading: some View {
        if dynamicTypeSize.isAccessibilitySize {
            stackedHeading
        } else {
            // A long title, or large text, leaves no room for all three on one line.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    title.lineLimit(1)
                    moveMateTag
                    Spacer(minLength: 0)
                    date
                }
                stackedHeading
            }
        }
    }

    private var stackedHeading: some View {
        VStack(alignment: .leading, spacing: 4) {
            title
            moveMateTag
            date
        }
    }

    private var title: some View {
        Text(workout.title)
            .font(.title3.bold())
            .foregroundStyle(Theme.bright)
    }

    @ViewBuilder
    private var moveMateTag: some View {
        if workout.source == .movemate {
            Text("MoveMate")
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Theme.accent.opacity(0.2), in: .capsule)
                .foregroundStyle(Theme.accent)
                .fixedSize()
        }
    }

    private var date: some View {
        Text(HistoryFormat.weekdayAndDay(workout.startedAt))
            .font(.subheadline)
            .foregroundStyle(Theme.secondaryText)
            .fixedSize()
            .accessibilityLabel(HistoryFormat.date(workout.startedAt, now: now))
    }

    private var exercises: some View {
        VStack(alignment: .leading, spacing: dynamicTypeSize.isAccessibilitySize ? 8 : 3) {
            ForEach(workout.sortedExercises) { item in
                // SwiftUI can re-run a row on its own, without `body`'s check, after Undo has deleted
                // the workout and the exercise the import created.
                if item.isAlive {
                    exerciseRow(item)
                }
            }
        }
    }

    /// The name, and on the right the best set. Just the name when nothing was logged.
    private func exerciseRow(_ item: WorkoutExercise) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        return layout {
            Text(item.exercise?.name ?? "Exercise")
                .frame(maxWidth: .infinity, alignment: .leading)
            if let best = HistoryFormat.bestSet(item) {
                Text(best)
                    .fontWeight(.bold)
                    .monospacedDigit()
                    // Stays on one line beside the name, which wraps instead.
                    .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
            }
        }
        .font(.subheadline)
        .foregroundStyle(Theme.bright)
    }
}
