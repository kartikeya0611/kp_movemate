import SwiftUI
import WorkoutCore

/// The day's muscle groups, then Muse's day notes when there are any.
struct DayOverviewText: View {
    let day: PlanDay

    var body: some View {
        // Deleted a moment ago: SwiftUI may render this once more; read nothing from it.
        if day.isAlive {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(PlanSummary.topMuscleGroups(for: day, limit: 5).joined(separator: " · "))
            if let notes = PlanSummary.displayNotes(day.notes) {
                Text(notes)
                    .foregroundStyle(.secondary)
            }
        }
        .font(.body)
    }
}
