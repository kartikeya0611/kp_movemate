import SwiftUI
import WorkoutCore

/// One finished workout in the History list: title, date, duration, volume, a "MoveMate" tag for
/// imported Muse sessions, then each exercise with its best set.
struct HistoryCard: View {
    let workout: Workout
    let now: Date

    var body: some View {
        // Undoing an import deletes workouts while the History tab still holds their cards; read nothing from a deleted one.
        if workout.isAlive {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(workout.title)
                    .font(.headline)
                Spacer(minLength: 8)
                if workout.source == .movemate {
                    Text("MoveMate")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Theme.accent.opacity(0.2), in: .capsule)
                        .foregroundStyle(Theme.accent)
                }
            }
            HStack(spacing: 14) {
                Label(HistoryFormat.date(workout.startedAt, now: now), systemImage: "calendar")
                Label(HistoryFormat.duration(workout), systemImage: "clock")
                Label(HistoryFormat.volume(workout), systemImage: "scalemass")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .labelStyle(.titleAndIcon)

            VStack(alignment: .leading, spacing: 4) {
                ForEach(workout.sortedExercises) { item in
                    // SwiftUI can re-run a row on its own, without `body`'s check, after Undo has deleted
                    // the workout and the exercise the import created.
                    if item.isAlive {
                        Text(Self.line(for: item))
                            .font(.subheadline)
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: .rect(cornerRadius: 16))
        .contentShape(.rect(cornerRadius: 16))
    }

    /// "Lat Pulldown · 72.5 × 8", or just the name when nothing was logged.
    private static func line(for item: WorkoutExercise) -> String {
        let name = item.exercise?.name ?? "Exercise"
        guard let best = WorkoutSummary.bestSetText(item) else { return name }
        return "\(name) · \(best)"
    }
}
