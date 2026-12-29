import SwiftData
import SwiftUI
import WorkoutCore

/// The unfinished workout, or nil. The value is the newest one that still exists. `$` gives the one a Resume bar is
/// shown for: nil while the workout's own screen is open, because the bar's clock stands still then.
@MainActor
@propertyWrapper
struct UnfinishedWorkout: DynamicProperty {
    @Environment(AppState.self) private var appState
    @Query(filter: #Predicate<Workout> { $0.finishedAt == nil }, sort: \Workout.startedAt, order: .reverse)
    private var unfinished: [Workout]

    var wrappedValue: Workout? {
        // One deleted a moment ago can still be in the query's results for one update.
        unfinished.first { $0.isAlive }
    }

    var projectedValue: Workout? {
        appState.presentedWorkout == nil ? wrappedValue : nil
    }
}
