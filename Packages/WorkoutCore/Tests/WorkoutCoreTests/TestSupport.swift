import Foundation

/// The real seed plan from the repo (`data/seed/plan.json`), read in place.
func seedPlanData() throws -> Data {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { url.deleteLastPathComponent() }
    return try Data(contentsOf: url.appending(path: "data/seed/plan.json"))
}
