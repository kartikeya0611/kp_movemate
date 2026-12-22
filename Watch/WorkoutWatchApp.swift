import SwiftUI

@main
struct WorkoutWatchApp: App {
    var body: some Scene {
        WindowGroup {
            VStack(spacing: 6) {
                Image(systemName: "dumbbell.fill")
                    .font(.title2)
                    .foregroundStyle(.tint)
                Text("Workout")
                    .font(.headline)
                Text("Open on iPhone")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
