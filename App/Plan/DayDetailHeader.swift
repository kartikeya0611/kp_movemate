import SwiftUI
import WorkoutCore

/// Gradient header with the day title, estimated length and exercise count.
struct DayDetailHeader: View {
    let day: PlanDay

    var body: some View {
        // Removed by a plan import a moment ago: SwiftUI may render this once more; read nothing from it.
        if day.isAlive {
            content
        }
    }

    private var content: some View {
        VStack(spacing: 8) {
            Text("Day \(day.sortOrder) · \(day.name)")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
            HStack(spacing: 16) {
                Label("\(PlanSummary.estimatedMinutes(for: day)) minutes", systemImage: "clock")
                Label("^[\(day.exercises.count) exercise](inflect: true)", systemImage: "dumbbell")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 170, alignment: .bottom)
        .padding()
        .background(Theme.cardGradient(sortOrder: day.sortOrder), in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .combine)
    }
}
