import SwiftData
import SwiftUI
import WorkoutCore

/// Home: greeting, this week's strip, and a swipeable card per plan day.
struct PlanHomeView: View {
    @Query(sort: \PlanDay.sortOrder) private var days: [PlanDay]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PlanGreetingView()
                    WeekStripView(planDayCount: days.count)
                    Text("Workouts")
                        .font(.title2.bold())
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 12) {
                            ForEach(days) { day in
                                NavigationLink(value: day) {
                                    PlanDayCard(day: day)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .scrollTargetBehavior(.viewAligned)
                    .scrollIndicators(.hidden)
                }
                .padding()
            }
            .background(Theme.background)
            .navigationDestination(for: PlanDay.self) { day in
                DayDetailView(day: day)
            }
        }
    }
}

#Preview {
    PlanHomeView()
        .modelContainer(PreviewPlan.container)
}
