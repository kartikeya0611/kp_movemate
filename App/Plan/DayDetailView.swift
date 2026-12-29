import SwiftUI
import WorkoutCore

/// One plan day: what it trains, Muse's notes and the exercise list.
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
        let exercises = day.livingExercises
        return ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                DayDetailHeader(day: day)
                    .padding(.bottom, 8)
                if let notes = PlanSummary.displayNotes(day.notes) {
                    Text(notes)
                        .foregroundStyle(Theme.secondaryText)
                        .padding(.bottom, 8)
                }
                if exercises.isEmpty {
                    Text("No exercises yet")
                        .foregroundStyle(Theme.secondaryText)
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
