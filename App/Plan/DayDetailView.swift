import SwiftUI
import WorkoutCore

/// One plan day: header, overview and the exercise list.
struct DayDetailView: View {
    let day: PlanDay

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                DayDetailHeader(day: day)
                Text("Overview")
                    .font(.title3.bold())
                DayOverviewText(day: day)
                Text("Exercises")
                    .font(.title3.bold())
                    .padding(.top, 4)
                ForEach(day.sortedExercises) { item in
                    ExerciseRow(item: item)
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .background(Theme.background)
        .navigationTitle(day.name)
        .navigationBarTitleDisplayMode(.inline)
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
