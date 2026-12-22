#if DEBUG
import SwiftData
import SwiftUI
import WorkoutCore

/// An in-memory store seeded with the bundled plan, for SwiftUI previews only.
@MainActor
enum PreviewPlan {
    static let container: ModelContainer = {
        do {
            let container = try ModelContainer(
                for: Schema(WorkoutSchema.models),
                configurations: ModelConfiguration(isStoredInMemoryOnly: true)
            )
            if let url = Bundle.main.url(forResource: "plan", withExtension: "json") {
                try PlanImporter.seedIfEmpty(context: container.mainContext, planData: Data(contentsOf: url))
            }
            return container
        } catch {
            fatalError("Preview store failed: \(error)")
        }
    }()

    static func day(named name: String) -> PlanDay {
        let days = (try? container.mainContext.fetch(FetchDescriptor<PlanDay>())) ?? []
        guard let day = days.first(where: { $0.name == name }) else { fatalError("No plan day named \(name)") }
        return day
    }
}
#endif
