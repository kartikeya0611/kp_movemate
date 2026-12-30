import SwiftUI
import WorkoutCore

/// The cards of the Progress tab, top to bottom.
struct ProgressOverviewView: View {
    let overview: ProgressOverview
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let workout = overview.lastWorkout {
                LastWorkoutCard(workout: workout, now: now)
                    // Another workout starts with 3 rows again.
                    .id(workout.date)
                if !overview.improvements.isEmpty {
                    ImprovementsCard(improvements: overview.improvements)
                }
                WeeksChart(weeks: overview.weeks, now: now)
            } else {
                Text("Finish a workout and your progress shows up here.")
                    .foregroundStyle(.secondary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.surface, in: .rect(cornerRadius: 16))
            }
            VStack(spacing: 0) {
                link("Muscles", to: .muscles)
                Divider()
                if overview.lastWorkout != nil, overview.hasExercises {
                    link("All exercises", to: .exercises)
                    Divider()
                }
                link("Body weight", value: bodyWeight, to: .bodyWeight)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .background(Theme.surface, in: .rect(cornerRadius: 16))
        }
        .padding()
    }

    /// "80.4 kg", or "Add".
    private var bodyWeight: String {
        overview.latestWeightKg.map { "\(WorkoutSummary.formatWeight($0)) kg" } ?? "Add"
    }

    private func link(_ title: String, value: String? = nil, to route: ProgressRoute) -> some View {
        NavigationLink(value: route) {
            ProgressLine {
                Text(title)
            } detail: {
                HStack(spacing: 6) {
                    if let value { Text(value) }
                    Image(systemName: "chevron.right")
                        .accessibilityHidden(true)
                }
                .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
    }
}

#Preview("Empty") {
    NavigationStack {
        ScrollView { ProgressOverviewView(overview: PreviewProgress.empty, now: .now) }
            .navigationTitle("Progress")
    }
}

#Preview("First weeks") {
    NavigationStack {
        ScrollView { ProgressOverviewView(overview: PreviewProgress.firstWeeks, now: .now) }
            .navigationTitle("Progress")
    }
}

#Preview("Months") {
    NavigationStack {
        ScrollView { ProgressOverviewView(overview: PreviewProgress.months, now: .now) }
            .navigationTitle("Progress")
    }
}
