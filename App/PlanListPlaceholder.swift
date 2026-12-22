import SwiftData
import SwiftUI
import WorkoutCore

/// Temporary plan list, replaced by PlanHomeView in the next step.
struct PlanListPlaceholder: View {
    @Query(sort: \PlanDay.sortOrder) private var days: [PlanDay]

    var body: some View {
        List(days) { day in
            Text(day.name)
        }
    }
}
