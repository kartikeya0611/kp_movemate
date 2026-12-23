import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct PlanPreviewTests {
    /// A store seeded with the real plan.
    private func seededContext() throws -> ModelContext {
        let ctx = try makeContext()
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        return ctx
    }

    /// The seed plan file after `edit` has changed its JSON, read the way pasted text is.
    private func file(
        _ edit: (inout [String: Any]) throws -> Void = { _ in }
    ) throws -> (file: PlanFile, source: ImportSource) {
        var root = try #require(try JSONSerialization.jsonObject(with: seedPlanData()) as? [String: Any])
        try edit(&root)
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        let read = try ImportFile.read(data: data)
        guard case let .plan(plan) = read.file else { throw ImportError(field: nil, line: nil, reason: "not a plan") }
        return (plan, read.source)
    }

    private func preview(_ ctx: ModelContext, edit: (inout [String: Any]) throws -> Void = { _ in }) throws -> PlanImportPreview {
        let read = try file(edit)
        return try PlanImporter.preview(read.file, source: read.source, context: ctx)
    }

    /// Edits the JSON of one day in `root`.
    private func editDay(_ name: String, in root: inout [String: Any], _ edit: (inout [String: Any]) -> Void) throws {
        var days = try #require(root["planDays"] as? [[String: Any]])
        let index = try #require(days.firstIndex { $0["name"] as? String == name })
        edit(&days[index])
        root["planDays"] = days
    }

    private func exercises(of day: [String: Any]) -> [[String: Any]] { day["exercises"] as? [[String: Any]] ?? [] }

    @Test func sameFileHasNoChanges() throws {
        let result = try preview(try seededContext())
        #expect(result.unchangedDays == ["Pull", "Push", "Legs", "Upper", "Delts + Arms"])
        #expect(result.addedDays.isEmpty && result.changedDays.isEmpty && result.missingDays.isEmpty)
        #expect(result.libraryLines.isEmpty && result.skipped.isEmpty)
        #expect(result.renameHint == nil && result.dayOrder == nil)
        #expect(!result.hasChanges(removingMissing: true))
    }

    @Test func changedDayLines() throws {
        let result = try preview(try seededContext()) { root in
            try editDay("Pull", in: &root) { day in
                var items = exercises(of: day)
                items[0]["targetSets"] = 4          // Lat Pulldown 3 -> 4
                items[0]["restSeconds"] = 120       // 150 -> 120
                items.remove(at: 1)                 // Single-Arm Cable Lat Pulldown
                items.removeAll { $0["exercise"] as? String == "Cable Rope Face Pull" }
                items.insert(
                    ["exercise": "Cable Rope Face Pull", "targetSets": 3, "repRangeLow": 10, "repRangeHigh": 12,
                     "restSeconds": 60, "notes": ""], at: 1)
                day["exercises"] = items
            }
        }
        // Face Pull moves up from the end of the day to second place, so the order changed too.
        #expect(result.changedDays == [
            .init(name: "Pull", lines: [
                "Lat Pulldown: 3→4 sets, rest 150→120 s",
                "Cable Rope Face Pull: 2→3 sets, reps 15–20→10–12, rest 90→60 s",
                "− Single-Arm Cable Lat Pulldown",
                "Order changed",
            ])
        ])
        #expect(result.unchangedDays == ["Push", "Legs", "Upper", "Delts + Arms"])
        #expect(result.hasChanges(removingMissing: false))
    }

    @Test func addedAndRemovedExerciseLines() throws {
        let result = try preview(try seededContext()) { root in
            try editDay("Pull", in: &root) { day in
                var items = exercises(of: day)
                items.removeAll { $0["exercise"] as? String == "Dumbbell Hammer Curl" }
                // Not in the Pull day, but in the library: a short file may use it.
                items.append(["exercise": "Pec Deck Fly", "targetSets": 3, "repRangeLow": 10, "repRangeHigh": 10,
                              "restSeconds": 90, "notes": ""])
                items.append(["exercise": "Treadmill Incline Walk", "targetSets": 1, "restSeconds": 0, "notes": ""])
                day["exercises"] = items
            }
        }
        #expect(result.changedDays.first?.lines == [
            "+ Pec Deck Fly 3×10",
            "+ Treadmill Incline Walk 1 set",
            "− Dumbbell Hammer Curl",
        ])
    }

    @Test func addedDay() throws {
        let result = try preview(try seededContext()) { root in
            var days = try #require(root["planDays"] as? [[String: Any]])
            days.append([
                "name": "Core", "sortOrder": 6,
                "exercises": [
                    ["exercise": "Hanging Leg Raises", "targetSets": 3, "repRangeLow": 10, "repRangeHigh": 15,
                     "restSeconds": 60, "notes": ""],
                    ["exercise": "Treadmill Incline Walk", "targetSets": 1, "restSeconds": 0, "notes": ""],
                ],
            ])
            root["planDays"] = days
        }
        #expect(result.addedDays == [.init(name: "Core", lines: ["+ Hanging Leg Raises 3×10–15", "+ Treadmill Incline Walk 1 set"])])
        #expect(result.unchangedDays.count == 5)
        #expect(result.dayOrder == nil)     // tacked on at the end
        #expect(result.hasChanges(removingMissing: false))
    }

    @Test func missingDaysCountLinks() throws {
        let ctx = try seededContext()
        let days = try ctx.fetch(FetchDescriptor<PlanDay>())
        let legs = try #require(days.first { $0.name == "Legs" })
        let lat = try #require(try ctx.fetch(FetchDescriptor<Exercise>()).first { $0.name == "Lat Pulldown" })
        for offset in 0..<2 {
            let workout = logWorkout(ctx, exercise: lat, startedAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(offset) * 86_400),
                                     sets: [(1, nil, .normal, 50, 10)])
            workout.planDay = legs
        }
        logWorkout(ctx, exercise: lat, startedAt: Date(timeIntervalSince1970: 1_800_000_000), sets: [(1, nil, .normal, 50, 10)])  // no day

        let result = try preview(ctx) { root in
            root["planDays"] = (root["planDays"] as? [[String: Any]] ?? []).filter { $0["name"] as? String != "Legs" }
        }
        #expect(result.missingDays == [.init(name: "Legs", linkedWorkouts: 2)])
        #expect(!result.hasChanges(removingMissing: false))
        #expect(result.hasChanges(removingMissing: true))
    }

    @Test func oneDayFile() throws {
        let result = try preview(try seededContext()) { root in
            root["planDays"] = (root["planDays"] as? [[String: Any]] ?? []).filter { $0["name"] as? String == "Pull" }
        }
        #expect(result.unchangedDays == ["Pull"])
        #expect(result.missingDays.map(\.name) == ["Push", "Legs", "Upper", "Delts + Arms"])
        #expect(result.renameHint == nil)
        #expect(!result.hasChanges(removingMissing: false))
        #expect(result.hasChanges(removingMissing: true))
    }

    @Test func libraryUpdates() throws {
        let result = try preview(try seededContext()) { root in
            var library = try #require(root["exercises"] as? [[String: Any]])
            let index = try #require(library.firstIndex { $0["name"] as? String == "Lat Pulldown" })
            library[index]["primaryMuscles"] = ["lats", "biceps"]
            library[index]["formCues"] = ["Drive elbows down"]
            library[index]["defaultRestSeconds"] = 120
            library.append(["name": "Cable Fly", "primaryMuscles": ["chest"], "equipment": "cable",
                            "isUnilateral": false, "defaultRestSeconds": 75, "formCues": []])
            root["exercises"] = library
        }
        let lat = try #require(try seededContext().fetch(FetchDescriptor<Exercise>()).first { $0.name == "Lat Pulldown" })
        let oldMuscles = lat.primaryMuscles.joined(separator: ", ")
        #expect(result.libraryLines == [
            "Lat Pulldown: muscles \(oldMuscles)→lats, biceps, form cues changed, rest 150→120 s",
            "New: Cable Fly",
        ])
        #expect(result.hasChanges(removingMissing: false))
        #expect(result.changedDays.isEmpty)
    }

    @Test func duplicateDayInFileSkipped() throws {
        let result = try preview(try seededContext()) { root in
            var days = try #require(root["planDays"] as? [[String: Any]])
            var second = try #require(days.first { $0["name"] as? String == "Pull" })
            second["name"] = "  pull "
            second["exercises"] = [] as [[String: Any]]
            days.append(second)
            root["planDays"] = days
        }
        #expect(result.skipped == ["Second 'pull' in the file"])
        #expect(result.unchangedDays.contains("Pull"))
        #expect(!result.hasChanges(removingMissing: true))
    }

    @Test func duplicateLibraryEntryInFileSkipped() throws {
        let result = try preview(try seededContext()) { root in
            var library = try #require(root["exercises"] as? [[String: Any]])
            var copy = try #require(library.first)
            copy["name"] = (copy["name"] as? String ?? "").uppercased()
            copy["defaultRestSeconds"] = 5
            library.append(copy)
            root["exercises"] = library
        }
        #expect(result.skipped == ["Second 'LAT PULLDOWN' in the file"])
        #expect(result.libraryLines.isEmpty)
    }

    @Test func renameHint() throws {
        let result = try preview(try seededContext()) { root in
            var days = try #require(root["planDays"] as? [[String: Any]])
            days.removeAll { $0["name"] as? String == "Pull" }
            days.append(["name": "Pull A", "sortOrder": 1, "exercises": [] as [[String: Any]]])
            root["planDays"] = days
        }
        #expect(result.addedDays.map(\.name) == ["Pull A"])
        #expect(result.missingDays.map(\.name) == ["Pull"])
        #expect(result.renameHint == "Looks like a rename? Turn on 'Also remove' to replace Pull with Pull A")
    }

    @Test func noRenameHintWhenSeveralAreAdded() throws {
        let result = try preview(try seededContext()) { root in
            var days = try #require(root["planDays"] as? [[String: Any]])
            days.removeAll { $0["name"] as? String == "Pull" }
            for name in ["A", "B"] { days.append(["name": name, "sortOrder": 8, "exercises": [] as [[String: Any]]]) }
            root["planDays"] = days
        }
        #expect(result.renameHint == nil)
    }

    @Test func dayOrderWhenTie() throws {
        let result = try preview(try seededContext()) { root in
            var days = try #require(root["planDays"] as? [[String: Any]])
            days.append(["name": "Core", "sortOrder": 2, "exercises": [] as [[String: Any]]])
            root["planDays"] = days
        }
        // Push and Core are both 2: by name, Core comes first.
        #expect(result.dayOrder == ["Pull", "Core", "Push", "Legs", "Upper", "Delts + Arms"])
    }

    @Test func movingADayChangesTheOrder() throws {
        let result = try preview(try seededContext()) { root in
            try editDay("Pull", in: &root) { $0["sortOrder"] = 9 }
        }
        #expect(result.changedDays == [.init(name: "Pull", lines: ["Day position changed"])])
        #expect(result.dayOrder == ["Push", "Legs", "Upper", "Delts + Arms", "Pull"])
    }

    @Test func dayExerciseFromLibraryAccepted() throws {
        let result = try preview(try seededContext()) { root in
            root["exercises"] = [] as [[String: Any]]
            root["planDays"] = [[
                "name": "Pull", "sortOrder": 1,
                "exercises": [["exercise": "Lat Pulldown", "targetSets": 3, "repRangeLow": 8, "repRangeHigh": 12,
                               "restSeconds": 150, "notes": ""]],
            ]]
        }
        #expect(result.changedDays.first?.lines.contains("− Single-Arm Cable Lat Pulldown") == true)
        #expect(result.libraryLines.isEmpty)
    }

    @Test func unknownExerciseError() throws {
        let ctx = try seededContext()
        let read = try file { root in
            var days = try #require(root["planDays"] as? [[String: Any]])
            var pull = days[0]
            var items = exercises(of: pull)
            items[0]["exercise"] = "Zottman Curl"
            pull["exercises"] = items
            days[0] = pull
            root["planDays"] = days
        }
        let error = try #require(throws: ImportError.self) {
            try PlanImporter.preview(read.file, source: read.source, context: ctx)
        }
        #expect(error.field == "planDays[0].exercises[0].exercise")
        #expect(error.reason.contains("Zottman Curl"))
        let line = try #require(error.line)
        let lines = read.source.json.split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines[line - 1 - read.source.lineOffset].contains("\"Zottman Curl\""))
    }

    @Test func previewSavesNothing() throws {
        let ctx = try seededContext()
        #expect(!ctx.hasChanges)
        let before = (try ctx.fetchCount(FetchDescriptor<PlanDay>()), try ctx.fetchCount(FetchDescriptor<PlanExercise>()),
                      try ctx.fetchCount(FetchDescriptor<Exercise>()))
        _ = try preview(ctx) { root in
            try editDay("Pull", in: &root) { $0["exercises"] = [] as [[String: Any]] }
            root["exercises"] = [["name": "Brand New", "primaryMuscles": ["x"], "equipment": "e",
                                  "isUnilateral": false, "defaultRestSeconds": 60, "formCues": []]]
        }
        #expect(!ctx.hasChanges)
        #expect(try ctx.fetchCount(FetchDescriptor<PlanDay>()) == before.0)
        #expect(try ctx.fetchCount(FetchDescriptor<PlanExercise>()) == before.1)
        #expect(try ctx.fetchCount(FetchDescriptor<Exercise>()) == before.2)
    }
}
