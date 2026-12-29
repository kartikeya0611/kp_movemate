import SwiftUI
import WorkoutCore

/// A large swipeable card for one plan day.
struct PlanDayCard: View {
    let day: PlanDay

    var body: some View {
        // Removed by a plan import a moment ago: SwiftUI may render this card once more; read nothing from it.
        if day.isAlive {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 6) {
            Spacer()
            Text("Day \(day.sortOrder) · \(day.name)")
                .font(.title2.bold())
            Text(PlanSummary.topMuscleGroups(for: day).joined(separator: " · "))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            // Side by side normally; stacked when large text leaves no room for one line.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .bottom) {
                    stats(stacked: false)
                    Spacer()
                    chevron
                }
                VStack(alignment: .leading, spacing: 8) {
                    stats(stacked: true)
                    chevron.frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.top, 6)
        }
        .padding()
        .frame(minHeight: 250)
        .containerRelativeFrame(.horizontal) { width, _ in width * 0.85 }
        .background(Theme.cardGradient(sortOrder: day.sortOrder), in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .combine)
    }

    private func stats(stacked: Bool) -> some View {
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Label("\(PlanSummary.estimatedMinutes(for: day)) min", systemImage: "clock")
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            Label("\(day.exercises.count) exer.", systemImage: "dumbbell")
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.headline)
            .foregroundStyle(Theme.onAccent)
            .frame(width: 40, height: 40)
            .background(Theme.accent, in: .rect(cornerRadius: 12))
            .accessibilityHidden(true)
    }
}
