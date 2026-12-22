import SwiftData
import SwiftUI
import WorkoutCore

@main
struct WorkoutApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: WorkoutSchema.models)
    }
}
