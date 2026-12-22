import SwiftUI
import WorkoutCore

/// A large swipeable card for one plan day.
struct PlanDayCard: View {
    let day: PlanDay

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Spacer()
            Text("Day \(day.sortOrder) · \(day.name)")
                .font(.title2.bold())
            Text(PlanSummary.topMuscleGroups(for: day).joined(separator: " · "))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(alignment: .bottom) {
                Label("\(PlanSummary.estimatedMinutes(for: day)) min", systemImage: "clock")
                Label("\(day.exercises.count) exer.", systemImage: "dumbbell")
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.headline)
                    .foregroundStyle(.black)
                    .frame(width: 40, height: 40)
                    .background(Theme.lime, in: .rect(cornerRadius: 12))
                    .accessibilityHidden(true)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.top, 6)
        }
        .padding()
        .frame(height: 250)
        .containerRelativeFrame(.horizontal) { width, _ in width * 0.85 }
        .background(Theme.cardGradient(sortOrder: day.sortOrder), in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .combine)
    }
}
