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

    private var content: some View {
        let exercises = day.sortedExercises.filter(\.isAlive)
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                DayDetailHeader(day: day)
                Text("Overview")
                    .font(.title3.bold())
                DayOverviewText(day: day)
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
