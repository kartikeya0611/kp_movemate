import SwiftData
import SwiftUI
import WorkoutCore

/// A workout under the calendar: what it trained, its title, and when, how long and how many sets.
struct CalendarWorkoutRow: View {
    let workout: Workout
    let open: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // As for `HistoryCard`: read nothing from a deleted workout.
        if workout.isAlive {
            Button(action: open) {
                content
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("calendar-row")
        }
    }

    private var content: some View {
        HStack(spacing: 12) {
            // At the largest sizes the picture sits above the words, which then have the whole width.
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 12))
            layout {
                picture
                VStack(alignment: .leading, spacing: 2) {
                    Text(workout.title)
                        .font(.headline)
                    Text(details)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                }
                .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.bold())
                .foregroundStyle(Theme.secondaryText)
                .accessibilityHidden(true)
        }
        .padding(12)
        .background(Theme.surface, in: .rect(cornerRadius: 16))
        .contentShape(.rect(cornerRadius: 16))
    }

    /// The trained muscles; for cardio and for muscles that aren't known, the equipment icon instead.
    @ViewBuilder
    private var picture: some View {
        let parts = TrainedParts.parts(in: [workout], targets: BodyLibrary.targets)
        if parts.isEmpty {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(Theme.secondaryText)
                .frame(width: 44, height: 64)
                .accessibilityHidden(true)
        } else {
            BodyThumbnail(
                parts: parts, side: BodyCrop.side(for: parts), crop: .whole, size: CGSize(width: 44, height: 64))
        }
    }

    private var symbol: String {
        let exercises = workout.sortedExercises.compactMap { $0.isAlive ? $0.exercise : nil }
        // A walk before the weights doesn't make it a walk.
        let exercise = exercises.first { $0.kind != .cardio } ?? exercises.first
        return EquipmentSymbol.name(for: exercise?.equipment ?? "")
    }

    /// "8:10 AM · 58 min · 21 sets"; cardio on its own has no sets to count.
    private var details: String {
        var details = [
            workout.startedAt.formatted(date: .omitted, time: .shortened),
            HistoryFormat.duration(workout),
        ]
        let isCardioOnly = workout.exercises.allSatisfy { $0.isAlive && $0.exercise?.kind == .cardio }
        if !isCardioOnly {
            let sets = WorkoutSummary.setCounts(workout).done
            details.append(sets == 1 ? "1 set" : "\(sets) sets")
        }
        return details.joined(separator: " · ")
    }
}

#Preview {
    CalendarWorkoutRow(workout: PreviewPlan.finishedWorkout()) {}
        .padding()
        .background(Theme.background)
        .modelContainer(PreviewPlan.container)
}
