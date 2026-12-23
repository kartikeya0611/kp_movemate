import Foundation
import SwiftData

/// First-launch work, guarded by flags in `UserDefaults` so each step runs only once.
/// Both steps leave their flag unset when they fail, so the next launch tries again.
@MainActor
public enum LaunchSetup {
    public static let planSeededKey = "planSeeded"
    public static let historyLoadedKey = "historyLoaded"

    /// Seeds Muse's plan once. If the store already has a plan (for example an install from before this flag existed),
    /// the seeder leaves it alone and we just record that the step is done.
    public static func seedPlanIfNeeded(context: ModelContext, defaults: UserDefaults, planData: Data) throws {
        guard !defaults.bool(forKey: planSeededKey) else { return }
        try PlanImporter.seedIfEmpty(context: context, planData: planData)
        defaults.set(true, forKey: planSeededKey)
    }

    /// Loads the bundled history once, and only after the plan has seeded (so workouts link to their plan days).
    /// While `planSeeded` is false this does nothing and leaves the flag unset, so the next launch tries both again.
    /// `historyData` is `nil` when the file isn't bundled; the flag stays unset so a later build that does bundle it
    /// still loads it. This load makes no undo record: it is setup, not an import the user chose.
    public static func loadHistoryIfNeeded(context: ModelContext, defaults: UserDefaults, historyData: Data?) throws {
        guard defaults.bool(forKey: planSeededKey) else { return }
        guard !defaults.bool(forKey: historyLoadedKey), let historyData else { return }
        try HistoryImporter.importHistory(context: context, data: historyData)
        defaults.set(true, forKey: historyLoadedKey)
    }
}
