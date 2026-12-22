import Foundation
import SwiftData
@testable import WorkoutCore

/// The real seed plan from the repo (`data/seed/plan.json`), read in place.
func seedPlanData() throws -> Data {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { url.deleteLastPathComponent() }
    return try Data(contentsOf: url.appending(path: "data/seed/plan.json"))
}

/// A fresh in-memory store with the full app schema.
@MainActor
func makeContext() throws -> ModelContext {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try ModelContainer(for: Schema(WorkoutSchema.models), configurations: config)
    return ModelContext(container)
}
