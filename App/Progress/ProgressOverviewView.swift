import SwiftUI
import WorkoutCore

/// The cards of the Progress tab, top to bottom.
struct ProgressOverviewView: View {
    let overview: ProgressOverview

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let workout = overview.lastWorkout {
                LastWorkoutCard(workout: workout)
                    // Another workout starts with 3 rows again.
                    .id(workout.date)
                if !overview.improvements.isEmpty {
                    ImprovementsCard(improvements: overview.improvements)
                }
                WeeksChart(weeks: overview.weeks)
                if overview.hasExercises {
                    NavigationLink(value: ProgressRoute.exercises) {
                        ProgressLine {
                            Text("All exercises")
                        } detail: {
                            Image(systemName: "chevron.right")
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 4)
                        .background(Theme.surface, in: .rect(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Text("Finish a workout and your progress shows up here.")
                    .foregroundStyle(.secondary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.surface, in: .rect(cornerRadius: 16))
            }
        }
        .padding()
    }
}

#Preview("Empty") {
    NavigationStack {
        ScrollView { ProgressOverviewView(overview: PreviewProgress.empty) }
            .navigationTitle("Progress")
    }
}

#Preview("First weeks") {
    NavigationStack {
        ScrollView { ProgressOverviewView(overview: PreviewProgress.firstWeeks) }
            .navigationTitle("Progress")
    }
}

#Preview("Months") {
    NavigationStack {
        ScrollView { ProgressOverviewView(overview: PreviewProgress.months) }
            .navigationTitle("Progress")
    }
}
