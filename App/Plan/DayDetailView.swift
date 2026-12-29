import SwiftUI
import WorkoutCore

/// One plan day: header, overview and the exercise list.
struct DayDetailView: View {
    @Environment(AppState.self) private var appState

    let day: PlanDay

    var body: some View {
        // The day may have been removed by a plan import a moment ago; SwiftUI can render this once more, so read nothing from it.
        if day.isAlive {
            content
        }
    }

    /// False when `DayOverviewText` would have nothing to show: no muscle groups and no notes.
    /// Only read while the day is alive.
    private var hasOverview: Bool {
        !PlanSummary.topMuscleGroups(for: day, limit: 5).isEmpty || PlanSummary.displayNotes(day.notes) != nil
    }

    private var content: some View {
        let exercises = day.livingExercises
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                DayDetailHeader(day: day)
                if hasOverview {
                    Text("Overview")
                        .font(.title3.bold())
                    DayOverviewText(day: day)
                }
                Text("Exercises")
                    .font(.title3.bold())
                    .padding(.top, 4)
                if exercises.isEmpty {
                    Text("No exercises yet")
                        .foregroundStyle(.secondary)
                }
                ForEach(exercises) { item in
                    ExerciseRow(item: item)
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .background(Theme.background)
        .navigationTitle(day.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit Day", systemImage: "pencil") {
                    appState.planEditor = .day(day)
                }
                .tint(Theme.bright)
            }
        }
        .safeAreaInset(edge: .bottom) {
            StartWorkoutBar(day: day)
        }
    }
}

#Preview("Pull") {
    NavigationStack {
        DayDetailView(day: PreviewPlan.day(named: "Pull"))
    }
    .modelContainer(PreviewPlan.container)
    .environment(AppState())
}

#Preview("Delts + Arms") {
    NavigationStack {
        DayDetailView(day: PreviewPlan.day(named: "Delts + Arms"))
    }
    .modelContainer(PreviewPlan.container)
    .environment(AppState())
}
