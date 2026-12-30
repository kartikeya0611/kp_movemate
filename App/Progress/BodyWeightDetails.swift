import SwiftUI
import WorkoutCore

/// The cards of the body weight screen. Tapping a row corrects it, swiping deletes it.
struct BodyWeightDetails: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Newest first.
    let entries: [BodyWeightEntry]
    let now: Date
    let edit: (BodyWeightEntry) -> Void
    let delete: (BodyWeightEntry) -> Void

    var body: some View {
        VStack(spacing: 12) {
            if let latest = entries.first {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Latest")
                            .font(.footnote)
                            .foregroundStyle(Theme.secondaryText)
                        Text(Self.weightText(latest))
                            .font(.title.bold())
                        Text(ProgressFormat.day(latest.date, now: now))
                            .font(.footnote)
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .accessibilityElement(children: .combine)
                    if entries.count > 1 {
                        ProgressLineChart(points: chartPoints, now: now)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.surface, in: .rect(cornerRadius: 16))
            }
            LazyVStack(spacing: 0) {
                ForEach(entries) { entry in
                    row(entry)
                }
            }
            .padding(.vertical, 4)
            .background(Theme.surface)
            // Also keeps a swiped row inside the card.
            .clipShape(.rect(cornerRadius: 16))
        }
        .padding()
    }

    private func row(_ entry: BodyWeightEntry) -> some View {
        VStack(spacing: 0) {
            if entry.id != entries.first?.id { Divider() }
            Button { edit(entry) } label: {
                ProgressLine {
                    Text(ProgressFormat.day(entry.date, now: now))
                } detail: {
                    VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing) {
                        Text(Self.weightText(entry))
                        if let waist = entry.waistCm {
                            Text("Waist \(WorkoutSummary.formatWeight(waist)) cm")
                                .font(.caption)
                                .foregroundStyle(Theme.secondaryText)
                        }
                    }
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .background(Theme.surface)
        .swipeActions {
            Button("Delete", systemImage: "trash", role: .destructive) { delete(entry) }
        }
    }

    /// The latest 30, like the exercise chart. The list has them all.
    private var chartPoints: [ProgressLineChart.Point] {
        entries.prefix(30).reversed().map {
            .init(id: $0.id, date: $0.date, height: $0.weightKg, spoken: Self.weightText($0))
        }
    }

    private static func weightText(_ entry: BodyWeightEntry) -> String {
        "\(WorkoutSummary.formatWeight(entry.weightKg)) kg"
    }
}

#Preview {
    NavigationStack {
        ScrollView {
            BodyWeightDetails(entries: PreviewProgress.bodyWeights, now: .now, edit: { _ in }, delete: { _ in })
        }
        .swipeActionsContainer()
        .navigationTitle("Body weight")
    }
}
