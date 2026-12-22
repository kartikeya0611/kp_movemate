import OSLog
import SwiftData
import SwiftUI
import WorkoutCore

/// The app's three tabs. Loads Muse's bundled plan and history on first launch.
struct RootView: View {
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        TabView {
            Tab("Plan", systemImage: "list.bullet.rectangle") {
                PlanHomeView()
            }
            Tab("History", systemImage: "clock.arrow.circlepath") {
                PlaceholderTab(title: "History", systemImage: "clock.arrow.circlepath",
                               message: "Your workouts will appear here once logging arrives.")
            }
            Tab("Progress", systemImage: "chart.line.uptrend.xyaxis") {
                PlaceholderTab(title: "Progress", systemImage: "chart.line.uptrend.xyaxis",
                               message: "Charts and personal records are coming in a later update.")
            }
        }
        .task { runLaunchSetup() }
    }

    /// First-launch work: seed Muse's plan, then load the bundled history. Each step is guarded by a flag and logs its own failure.
    private func runLaunchSetup() {
        // UI tests use a throwaway store, so they get throwaway flags and no personal history.
        let inMemory = ProcessInfo.processInfo.arguments.contains("-uiTestInMemory")
        let defaults = inMemory ? (UserDefaults(suiteName: UUID().uuidString) ?? .standard) : .standard

        if let url = Bundle.main.url(forResource: "plan", withExtension: "json") {
            do {
                try LaunchSetup.seedPlanIfNeeded(context: modelContext, defaults: defaults, planData: Data(contentsOf: url))
            } catch {
                Logger.seeding.error("Seeding the plan failed: \(String(describing: error))")
            }
        } else {
            Logger.seeding.error("plan.json is missing from the app bundle")
        }

        guard !inMemory else { return }
        do {
            // history.json is personal and git-ignored, so it may not be in the bundle.
            let historyData = try Bundle.main.url(forResource: "history", withExtension: "json")
                .map { try Data(contentsOf: $0) }
            try LaunchSetup.loadHistoryIfNeeded(context: modelContext, defaults: defaults, historyData: historyData)
        } catch {
            Logger.seeding.error("Loading the history failed: \(String(describing: error))")
        }
    }
}
