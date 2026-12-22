import Foundation
import Testing
@testable import WorkoutCore

struct PlanFileTests {
    @Test func decodesRealSeedPlan() throws {
        let plan = try PlanFile.decode(from: seedPlanData())
        #expect(plan.version == 1)
        #expect(plan.exercises.count == 36)
        #expect(plan.planDays.map(\.name) == ["Pull", "Push", "Legs", "Upper", "Delts + Arms"])
        #expect(plan.planDays.map(\.exercises.count) == [10, 9, 10, 10, 10])
        let walk = try #require(plan.planDays[0].exercises.last)
        #expect(walk.exercise == "Treadmill Incline Walk")
        #expect(walk.repRangeLow == nil && walk.repRangeHigh == nil)
    }

    @Test func ignoresUnknownFields() throws {
        let json = #"{"version":1,"extra":true,"exercises":[],"planDays":[{"name":"A","sortOrder":1,"exercises":[],"colour":"red"}]}"#
        #expect(try PlanFile.decode(from: Data(json.utf8)).planDays.count == 1)
    }

    @Test func badJSONNamesTheField() {
        let json = #"{"version":1,"exercises":[],"planDays":[{"name":"A","sortOrder":"one","exercises":[]}]}"#
        #expect {
            try PlanFile.decode(from: Data(json.utf8))
        } throws: { error in
            guard case let PlanImportError.invalidFile(field, _) = error else { return false }
            return field == "planDays[0].sortOrder"
        }
    }
}
