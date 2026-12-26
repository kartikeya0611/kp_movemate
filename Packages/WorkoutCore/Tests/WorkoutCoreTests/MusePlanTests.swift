import Foundation
import Testing
@testable import WorkoutCore

struct MusePlanTests {
    /// A valid plan of one day as JSON, after `edit` has changed it.
    private func json(_ edit: (inout [String: Any]) -> Void = { _ in }) throws -> String {
        var root: [String: Any] = [
            "version": 1,
            "exercises": [exercise()],
            "planDays": [day()],
            "removeDays": [String](),
        ]
        edit(&root)
        return String(decoding: try JSONSerialization.data(withJSONObject: root, options: .sortedKeys), as: UTF8.self)
    }

    private func exercise(_ changes: [String: Any] = [:]) -> [String: Any] {
        let base: [String: Any] = [
            "name": "Test Row", "primaryMuscles": ["back"], "equipment": "cable",
            "isUnilateral": false, "defaultRestSeconds": 90, "formCues": ["Slow"],
        ]
        return base.merging(changes) { $1 }
    }

    private func row(_ changes: [String: Any] = [:]) -> [String: Any] {
        let base: [String: Any] = [
            "exercise": "Test Row", "targetSets": 3, "repRangeLow": 8, "repRangeHigh": 12,
            "restSeconds": 90, "notes": "", "supersetGroup": NSNull(),
        ]
        return base.merging(changes) { $1 }
    }

    private func day(_ changes: [String: Any] = [:]) -> [String: Any] {
        let base: [String: Any] = ["name": "Pull", "sortOrder": 1, "notes": NSNull(), "exercises": [row()]]
        return base.merging(changes) { $1 }
    }

    private func planJSON(day changes: [String: Any]) throws -> String {
        try json { $0["planDays"] = [day(changes)] }
    }

    private func planJSON(row changes: [String: Any]) throws -> String {
        try planJSON(day: ["exercises": [row(changes)]])
    }

    private func planJSON(exercise changes: [String: Any]) throws -> String {
        try json { $0["exercises"] = [exercise(changes)] }
    }

    private func days(_ count: Int) -> [[String: Any]] {
        (0..<count).map { day(["name": "Day \($0)", "sortOrder": $0]) }
    }

    private func expectRefused(_ json: String, field: String?, sourceLocation: SourceLocation = #_sourceLocation) {
        let error = #expect(throws: ImportError.self, sourceLocation: sourceLocation) { try MusePlan.read(json) }
        #expect(error?.field == field, sourceLocation: sourceLocation)
    }

    // MARK: Accepted

    @Test func readsAPlan() throws {
        let read = try MusePlan.read(try json { $0["removeDays"] = [" Upper "] })
        #expect(read.plan.file.planDays.map(\.name) == ["Pull"])
        #expect(read.plan.file.exercises.map(\.name) == ["Test Row"])
        #expect(read.plan.removeDays == ["Upper"])
    }

    @Test func missingOrNullRemoveDaysMeansNone() throws {
        #expect(try MusePlan.read(try json { $0["removeDays"] = nil }).plan.removeDays.isEmpty)
        #expect(try MusePlan.read(try json { $0["removeDays"] = NSNull() }).plan.removeDays.isEmpty)
    }

    /// The reader of pasted text would take what stands between the fences for the plan. It needs a line break
    /// to see a fence, and JSON may contain some kinds as they are.
    @Test(arguments: ["\n", "\u{2028}", "\u{2029}", "\u{85}"])
    func codeFencesInANoteAreJustText(lineBreak: String) throws {
        let note = "Tempo:\(lineBreak)```\(lineBreak)3-1-1 {slow}\(lineBreak)```\(lineBreak)Then rest"
        let plan = try MusePlan.read(try planJSON(row: ["notes": note])).plan
        #expect(plan.file.planDays[0].exercises[0].notes == note)
    }

    /// The inbox hands over the JSON alone, so anything around it means something is wrong.
    @Test func textAroundThePlanIsRefused() throws {
        let plan = try json()
        expectRefused("```json\n\(plan)\n```", field: nil)
        expectRefused("Here it is: \(plan) Enjoy", field: nil)
    }

    @Test func edgesAreAccepted() throws {
        let family = "👨‍👩‍👧"   // one character made of several parts
        let accepted = [
            try json { $0["planDays"] = days(14) },
            try json { $0["planDays"] = [[String: Any]](); $0["removeDays"] = ["Upper"] },
            try planJSON(day: ["exercises": Array(repeating: row(), count: 30)]),
            try planJSON(day: ["name": "  " + String(repeating: family, count: 100) + " "]),
            try planJSON(day: ["notes": String(repeating: family, count: 1000)]),
            try planJSON(row: ["notes": String(repeating: "a", count: 1000)]),
            try planJSON(row: ["targetSets": 1]), try planJSON(row: ["targetSets": 20]),
            try planJSON(row: ["repRangeLow": 1, "repRangeHigh": 200]),
            try planJSON(row: ["repRangeLow": 8, "repRangeHigh": 8]),
            try planJSON(row: ["repRangeLow": NSNull(), "repRangeHigh": NSNull()]),
            try planJSON(row: ["repRangeLow": NSNull(), "repRangeHigh": 5]),
            try planJSON(row: ["restSeconds": 0]), try planJSON(row: ["restSeconds": 1800]),
            try planJSON(row: ["supersetGroup": 9_007_199_254_740_991]),
            try planJSON(exercise: ["name": String(repeating: "n", count: 100)]),
            try planJSON(exercise: ["formCues": [String(repeating: "c", count: 1000)]]),
            try planJSON(exercise: ["defaultRestSeconds": 0]), try planJSON(exercise: ["defaultRestSeconds": 1800]),
        ]
        for plan in accepted {
            #expect(throws: Never.self) { try MusePlan.read(plan) }
        }
    }

    // MARK: Refused

    @Test(arguments: [0, 21]) func setsOutOfRange(sets: Int) throws {
        expectRefused(try planJSON(row: ["targetSets": sets]), field: "planDays[0].exercises[0].targetSets")
    }

    @Test(arguments: [0, 201]) func repsOutOfRange(reps: Int) throws {
        expectRefused(try planJSON(row: ["repRangeLow": reps, "repRangeHigh": NSNull()]), field: "planDays[0].exercises[0].repRangeLow")
        expectRefused(try planJSON(row: ["repRangeLow": NSNull(), "repRangeHigh": reps]), field: "planDays[0].exercises[0].repRangeHigh")
    }

    @Test func lowRepsAboveHigh() throws {
        expectRefused(try planJSON(row: ["repRangeLow": 9, "repRangeHigh": 8]), field: "planDays[0].exercises[0].repRangeHigh")
    }

    @Test(arguments: [-1, 1801]) func restOutOfRange(seconds: Int) throws {
        expectRefused(try planJSON(row: ["restSeconds": seconds]), field: "planDays[0].exercises[0].restSeconds")
        expectRefused(try planJSON(exercise: ["defaultRestSeconds": seconds]), field: "exercises[0].defaultRestSeconds")
    }

    @Test(arguments: ["", " \n ", String(repeating: "n", count: 101)]) func badNames(name: String) throws {
        expectRefused(try planJSON(day: ["name": name]), field: "planDays[0].name")
        expectRefused(try planJSON(row: ["exercise": name]), field: "planDays[0].exercises[0].exercise")
        expectRefused(try planJSON(exercise: ["name": name]), field: "exercises[0].name")
        expectRefused(try json { $0["removeDays"] = ["Upper", name] }, field: "removeDays[1]")
    }

    @Test func textsTooLong() throws {
        let long = String(repeating: "a", count: 1001)
        expectRefused(try planJSON(day: ["notes": long]), field: "planDays[0].notes")
        expectRefused(try planJSON(row: ["notes": long]), field: "planDays[0].exercises[0].notes")
        expectRefused(try planJSON(exercise: ["formCues": ["ok", long]]), field: "exercises[0].formCues[1]")
    }

    @Test func wrongNumberOfDaysOrExercises() throws {
        expectRefused(try json { $0["planDays"] = days(15) }, field: "planDays")
        expectRefused(try json { $0["planDays"] = [[String: Any]]() }, field: "planDays")
        expectRefused(try planJSON(day: ["exercises": [[String: Any]]()]), field: "planDays[0].exercises")
        expectRefused(try planJSON(day: ["exercises": Array(repeating: row(), count: 31)]), field: "planDays[0].exercises")
    }

    @Test func dayNamedTwice() throws {
        expectRefused(try json { $0["planDays"] = [day(), day(["name": " PULL "])] }, field: "planDays[1].name")
        expectRefused(try json { $0["removeDays"] = ["Upper", "pull "] }, field: "removeDays[1]")
        // The same name with its accents encoded in two ways, as in the inbox.
        let composed = "\u{C9}paules", split = "E\u{301}paules"
        expectRefused(
            try json { $0["planDays"] = [day(["name": composed]), day(["name": split])] }, field: "planDays[1].name")
    }

    @Test func numbersTooBigForTheInbox() throws {
        expectRefused(try planJSON(day: ["sortOrder": 9_007_199_254_740_992]), field: "planDays[0].sortOrder")
        expectRefused(try planJSON(row: ["supersetGroup": -9_007_199_254_740_992]), field: "planDays[0].exercises[0].supersetGroup")
    }

    @Test func wrongVersionOrShape() throws {
        expectRefused(try json { $0["version"] = 2 }, field: "version")
        expectRefused(try json { $0["version"] = nil }, field: "version")
        expectRefused(try json { $0["exercises"] = nil }, field: "exercises")
        expectRefused(try json { $0["removeDays"] = "Upper" }, field: "removeDays")
        expectRefused(try json { $0["removeDays"] = [1] }, field: "removeDays[0]")
        expectRefused("hello", field: nil)
        expectRefused(#"{"version":1,"workouts":[]}"#, field: nil)
    }

    @Test func sizeLimitCountsBytes() throws {
        // Equipment has no limit of its own, so it can fill the plan up to the exact size.
        let room = 200_000 - (try planJSON(exercise: ["equipment": ""])).utf8.count
        let full = try planJSON(exercise: ["equipment": String(repeating: "é", count: room / 2) + (room % 2 == 1 ? "e" : "")])
        #expect(full.utf8.count == 200_000)
        #expect(throws: Never.self) { try MusePlan.read(full) }
        let over = try planJSON(exercise: ["equipment": String(repeating: "e", count: room + 1)])
        expectRefused(over, field: "plan")
    }

    @Test func pastedFilesKeepTheirRules() throws {
        let pasted = try ImportFile.read(text: try planJSON(row: ["targetSets": 50, "restSeconds": 5000]))
        guard case let .plan(plan) = pasted.file else { Issue.record("not a plan"); return }
        #expect(plan.planDays[0].exercises[0].targetSets == 50)
    }
}
