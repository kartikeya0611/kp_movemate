import OSLog
import SwiftData
import SwiftUI
import WorkoutCore

/// The app's three tabs. Loads Muse's bundled plan on first launch.
struct RootView: View {
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        TabView {
            Tab("Plan", systemImage: "list.bullet.rectangle") {
                PlanListPlaceholder()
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
        .task { seedPlan() }
    }

    private func seedPlan() {
        guard let url = Bundle.main.url(forResource: "plan", withExtension: "json") else {
            Logger.seeding.error("plan.json is missing from the app bundle")
            return
        }
        do {
            try PlanImporter.seedIfEmpty(context: modelContext, planData: Data(contentsOf: url))
        } catch {
            Logger.seeding.error("Seeding the plan failed: \(String(describing: error))")
        }
    }
}
