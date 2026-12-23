import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct PlanApplyTests {
    /// A store seeded with the real plan.
    private func seededContext() throws -> ModelContext {
        let ctx = try makeContext()
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        return ctx
    }

    /// The seed plan file after `edit` has changed its JSON, read the way pasted text is.
    private func file(_ edit: (inout [String: Any]) throws -> Void = { _ in }) throws -> (file: PlanFile, source: ImportSource) {
        var root = try #require(try JSONSerialization.jsonObject(with: seedPlanData()) as? [String: Any])
        try edit(&root)
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        let read = try ImportFile.read(data: data)
        guard case let .plan(plan) = read.file else { throw ImportError(field: nil, line: nil, reason: "not a plan") }
        return (plan, read.source)
    }

    @discardableResult
    private func apply(
        _ ctx: ModelContext, removing: Bool = false, edit: (inout [String: Any]) throws -> Void = { _ in }
    ) throws -> String {
        let read = try file(edit)
        return try PlanImporter.apply(read.file, source: read.source, removingMissingDays: removing, context: ctx)
    }

    private func preview(_ ctx: ModelContext, edit: (inout [String: Any]) throws -> Void = { _ in }) throws -> PlanImportPreview {
        let read = try file(edit)
        return try PlanImporter.preview(read.file, source: read.source, context: ctx)
    }

    private func editDay(_ name: String, in root: inout [String: Any], _ edit: (inout [String: Any]) -> Void) throws {
        var days = try #require(root["planDays"] as? [[String: Any]])
        let index = try #require(days.firstIndex { $0["name"] as? String == name })
        edit(&days[index])
        root["planDays"] = days
    }

    private func exercises(of day: [String: Any]) -> [[String: Any]] { day["exercises"] as? [[String: Any]] ?? [] }

    /// Keeps only the days called `names`.
    private func keepDays(_ names: [String], in root: inout [String: Any]) {
        let days = root["planDays"] as? [[String: Any]] ?? []
        root["planDays"] = days.filter { names.contains($0["name"] as? String ?? "") }
    }

    private func day(_ name: String, in ctx: ModelContext) throws -> PlanDay {
        try #require(try ctx.fetch(FetchDescriptor<PlanDay>()).first { $0.name == name })
    }

    private func exercise(_ name: String, in ctx: ModelContext) throws -> Exercise {
        try #require(try ctx.fetch(FetchDescriptor<Exercise>()).first { $0.name == name })
    }

    /// Logs a workout of `dayName`, linked to that day.
    @discardableResult
    private func logDay(_ dayName: String, finished: Bool, in ctx: ModelContext, at date: Date) throws -> Workout {
        let planDay = try day(dayName, in: ctx)
        let workout = logWorkout(
            ctx, exercise: try exercise("Lat Pulldown", in: ctx), startedAt: date,
            sets: [(1, nil, .normal, 50, 10), (2, nil, .normal, 50, 9)], finished: finished)
        workout.planDay = planDay
        workout.title = dayName
        try ctx.save()
        return workout
    }

    private func counts(_ ctx: ModelContext) throws -> [Int] {
        [try ctx.fetchCount(FetchDescriptor<PlanDay>()), try ctx.fetchCount(FetchDescriptor<PlanExercise>()),
         try ctx.fetchCount(FetchDescriptor<Exercise>()), try ctx.fetchCount(FetchDescriptor<Workout>()),
         try ctx.fetchCount(FetchDescriptor<WorkoutSet>())]
    }

    // MARK: Replacing a day

    @Test func changedDayReplaced() throws {
        let ctx = try seededContext()
        let rowsBefore = try ctx.fetchCount(FetchDescriptor<PlanExercise>())
        let oldRowIDs = Set(try day("Pull", in: ctx).exercises.map(\.id))
        let message = try apply(ctx) { root in
            try editDay("Pull", in: &root) { day in
                var items = exercises(of: day)
                items[0]["targetSets"] = 4
                items[0]["restSeconds"] = 120
                items[0]["notes"] = "Pause at the bottom"
                items[1]["supersetGroup"] = 1
                items.removeLast()                                  // no treadmill walk any more
                items.swapAt(2, 3)
                day["exercises"] = items
                day["notes"] = "Heavy day"
                day["sortOrder"] = 7
            }
        }
        let pull = try day("Pull", in: ctx)
        #expect(pull.sortOrder == 7)
        #expect(pull.notes == "Heavy day")
        let rows = pull.sortedExercises
        #expect(rows.count == 9)
        #expect(rows.map(\.sortOrder) == Array(0..<9))
        #expect(rows[0].exercise?.name == "Lat Pulldown")
        #expect(rows[0].targetSets == 4 && rows[0].restSeconds == 120 && rows[0].notes == "Pause at the bottom")
        #expect(rows[1].supersetGroup == 1)
        #expect(rows[2].exercise?.name == "Straight-Arm Pulldown")
        #expect(rows[3].exercise?.name == "Chest-Supported Dumbbell Row")
        #expect(!rows.contains { $0.exercise?.kind == .cardio })
        // The old rows are gone from the store, not just detached.
        let all = try ctx.fetch(FetchDescriptor<PlanExercise>())
        #expect(all.count == rowsBefore - 10 + 9)
        #expect(!all.contains { oldRowIDs.contains($0.id) })
        #expect(all.allSatisfy { $0.planDay != nil })
        #expect(message == "Plan updated: 1 day changed")
    }

    @Test func oneDayFileKeepsOtherDays() throws {
        let ctx = try seededContext()
        let legs = try logDay("Legs", finished: true, in: ctx, at: Date(timeIntervalSince1970: 1_700_000_000))
        let pullWorkout = try logDay("Pull", finished: true, in: ctx, at: Date(timeIntervalSince1970: 1_700_100_000))
        let before = try ctx.fetch(FetchDescriptor<PlanDay>()).filter { $0.name != "Pull" }
            .map { ($0.name, $0.sortOrder, $0.sortedExercises.map(\.id)) }
        try apply(ctx) { root in
            keepDays(["Pull"], in: &root)
            try editDay("Pull", in: &root) { day in
                var items = exercises(of: day)
                items[0]["targetSets"] = 5
                day["exercises"] = items
            }
        }
        let after = try ctx.fetch(FetchDescriptor<PlanDay>()).filter { $0.name != "Pull" }
        #expect(after.count == 4)
        for entry in before {
            let match = try #require(after.first { $0.name == entry.0 })
            #expect(match.sortOrder == entry.1)
            #expect(match.sortedExercises.map(\.id) == entry.2)
        }
        #expect(legs.planDay?.name == "Legs")
        #expect(pullWorkout.planDay?.id == (try day("Pull", in: ctx)).id)
        #expect(try day("Pull", in: ctx).sortedExercises[0].targetSets == 5)
    }

    @Test func newDayIsAdded() throws {
        let ctx = try seededContext()
        let message = try apply(ctx) { root in
            var days = try #require(root["planDays"] as? [[String: Any]])
            days.append([
                "name": "Core", "sortOrder": 6, "notes": "Short",
                "exercises": [["exercise": "Lat Pulldown", "targetSets": 2, "repRangeLow": 8, "repRangeHigh": 10,
                               "restSeconds": 60, "notes": ""]],
            ])
            root["planDays"] = days
        }
        let core = try day("Core", in: ctx)
        #expect(core.sortOrder == 6 && core.notes == "Short")
        #expect(core.sortedExercises.first?.exercise?.name == "Lat Pulldown")
        #expect(try ctx.fetchCount(FetchDescriptor<PlanDay>()) == 6)
        #expect(message == "Plan updated: 1 day added")
    }

    // MARK: Removing days

    @Test func missingDaysStayByDefault() throws {
        let ctx = try seededContext()
        let linked = try logDay("Legs", finished: true, in: ctx, at: Date(timeIntervalSince1970: 1_700_000_000))
        try apply(ctx) { root in keepDays(["Pull"], in: &root) }
        #expect(try ctx.fetchCount(FetchDescriptor<PlanDay>()) == 5)
        #expect(linked.planDay?.name == "Legs")
    }

    @Test func removeMissingClearsLinks() throws {
        let ctx = try seededContext()
        let first = try logDay("Legs", finished: true, in: ctx, at: Date(timeIntervalSince1970: 1_700_000_000))
        let second = try logDay("Legs", finished: true, in: ctx, at: Date(timeIntervalSince1970: 1_700_100_000))
        let pullWorkout = try logDay("Pull", finished: true, in: ctx, at: Date(timeIntervalSince1970: 1_700_200_000))
        let legsRowIDs = Set(try day("Legs", in: ctx).exercises.map(\.id))
        let rowsBefore = try ctx.fetchCount(FetchDescriptor<PlanExercise>())

        let message = try apply(ctx, removing: true) { root in
            var days = try #require(root["planDays"] as? [[String: Any]])
            days.removeAll { $0["name"] as? String == "Legs" }
            root["planDays"] = days
        }

        #expect(try ctx.fetch(FetchDescriptor<PlanDay>()).map(\.name).sorted() == ["Delts + Arms", "Pull", "Push", "Upper"])
        #expect(try ctx.fetchCount(FetchDescriptor<PlanExercise>()) == rowsBefore - legsRowIDs.count)
        for workout in [first, second] {
            #expect(workout.planDay == nil)
            #expect(workout.title == "Legs")
            #expect(workout.sets.count == 2)
        }
        #expect(pullWorkout.planDay?.name == "Pull")
        #expect(message == "Plan updated: 1 day removed")
    }

    @Test func removingDayKeepsUnfinishedWorkout() throws {
        let ctx = try seededContext()
        let open = try logDay("Legs", finished: false, in: ctx, at: Date(timeIntervalSince1970: 1_700_000_000))
        try apply(ctx, removing: true) { root in
            var days = try #require(root["planDays"] as? [[String: Any]])
            days.removeAll { $0["name"] as? String == "Legs" }
            root["planDays"] = days
        }
        #expect(open.finishedAt == nil)
        #expect(open.planDay == nil)
        #expect(open.title == "Legs")
        #expect(open.sets.count == 2)
        #expect(open.exercises.count == 1)
    }

    @Test func fileWithNoDaysRemovesNothing() throws {
        let ctx = try seededContext()
        let linked = try logDay("Legs", finished: true, in: ctx, at: Date(timeIntervalSince1970: 1_700_000_000))
        let before = try counts(ctx)
        let message = try apply(ctx, removing: true) { root in root["planDays"] = [[String: Any]]() }
        #expect(try counts(ctx) == before)
        #expect(linked.planDay?.name == "Legs")
        #expect(message == "Plan is already up to date")
    }

    // MARK: Exercise library

    @Test func exercisesNeverDeleted() throws {
        let ctx = try seededContext()
        let exercisesBefore = try ctx.fetchCount(FetchDescriptor<Exercise>())
        try apply(ctx) { root in
            root["exercises"] = (root["exercises"] as? [[String: Any]] ?? []).filter {
                $0["name"] as? String != "Smith Machine Hip Thrust"
            }
            try editDay("Legs", in: &root) { day in
                day["exercises"] = exercises(of: day).filter { $0["exercise"] as? String != "Smith Machine Hip Thrust" }
            }
        }
        #expect(try ctx.fetchCount(FetchDescriptor<Exercise>()) == exercisesBefore)
        _ = try exercise("Smith Machine Hip Thrust", in: ctx)
        #expect(!(try day("Legs", in: ctx).exercises.contains { $0.exercise?.name == "Smith Machine Hip Thrust" }))
    }

    @Test func demoVideoNameKept() throws {
        let ctx = try seededContext()
        let hipThrust = try exercise("Smith Machine Hip Thrust", in: ctx)
        hipThrust.demoVideoName = "hip-thrust"
        try ctx.save()
        try apply(ctx) { root in
            var library = try #require(root["exercises"] as? [[String: Any]])
            let index = try #require(library.firstIndex { $0["name"] as? String == "Smith Machine Hip Thrust" })
            library[index]["formCues"] = ["Chin tucked"]
            library[index]["defaultRestSeconds"] = 111
            library[index]["primaryMuscles"] = [" glutes ", "hamstrings"]
            library[index]["equipment"] = "smith machine"
            library[index]["isUnilateral"] = true
            root["exercises"] = library
        }
        let updated = try exercise("Smith Machine Hip Thrust", in: ctx)
        #expect(updated.id == hipThrust.id)
        #expect(updated.demoVideoName == "hip-thrust")
        #expect(updated.formCues == ["Chin tucked"] && updated.defaultRestSeconds == 111)
        #expect(updated.primaryMuscles == ["glutes", "hamstrings"] && updated.equipment == "smith machine")
        #expect(updated.isUnilateral)
    }

    @Test func newExerciseIsAdded() throws {
        let ctx = try seededContext()
        let message = try apply(ctx) { root in
            var library = try #require(root["exercises"] as? [[String: Any]])
            library.append(["name": "Cable Fly", "primaryMuscles": ["chest"], "equipment": "cable",
                            "isUnilateral": false, "defaultRestSeconds": 75, "formCues": []])
            root["exercises"] = library
            try editDay("Push", in: &root) { day in
                var items = exercises(of: day)
                items.append(["exercise": "cable fly", "targetSets": 3, "repRangeLow": 10, "repRangeHigh": 12,
                              "restSeconds": 75, "notes": ""])
                day["exercises"] = items
            }
        }
        #expect(try exercise("Cable Fly", in: ctx).defaultRestSeconds == 75)
        #expect(try day("Push", in: ctx).sortedExercises.last?.exercise?.name == "Cable Fly")
        #expect(message == "Plan updated: 1 day changed, 1 exercise added")
    }

    // MARK: Names and repeat imports

    @Test func namesTrimmed() throws {
        let ctx = try seededContext()
        try apply(ctx) { root in
            var library = try #require(root["exercises"] as? [[String: Any]])
            library.append(["name": "  Plank  ", "primaryMuscles": [" abs "], "equipment": "bodyweight",
                            "isUnilateral": false, "defaultRestSeconds": 45, "formCues": []])
            root["exercises"] = library
            var days = try #require(root["planDays"] as? [[String: Any]])
            days.append(["name": "  Core  ", "sortOrder": 6, "exercises": [
                ["exercise": "plank", "targetSets": 2, "restSeconds": 45, "notes": ""]]])
            root["planDays"] = days
        }
        #expect(try ctx.fetch(FetchDescriptor<PlanDay>()).map(\.name).contains("Core"))
        #expect(!(try ctx.fetch(FetchDescriptor<PlanDay>()).map(\.name).contains("  Core  ")))
        let plank = try exercise("Plank", in: ctx)
        #expect(plank.primaryMuscles == ["abs"])
    }

    @Test func existingDayKeepsItsNameWhenCaseDiffers() throws {
        let ctx = try seededContext()
        try apply(ctx) { root in
            try editDay("Pull", in: &root) { $0["name"] = "  PULL " }
        }
        #expect(try ctx.fetchCount(FetchDescriptor<PlanDay>()) == 5)
        #expect(try ctx.fetch(FetchDescriptor<PlanDay>()).map(\.name).contains("Pull"))
    }

    @Test func applyTwiceSameStore() throws {
        let ctx = try seededContext()
        let edit: (inout [String: Any]) throws -> Void = { root in
            try editDay("Pull", in: &root) { day in
                var items = exercises(of: day)
                items[0]["targetSets"] = 4
                items[0]["notes"] = "  Slow  "
                items.append(["exercise": "Dumbbell Shrugs", "targetSets": 2, "restSeconds": 60, "notes": ""])
                day["exercises"] = items
                day["notes"] = "Heavy"
                day["sortOrder"] = 9
            }
            var library = try #require(root["exercises"] as? [[String: Any]])
            library[0]["formCues"] = ["One", "Two "]
            library[0]["equipment"] = "Cable "
            library[0]["primaryMuscles"] = [" lats ", "biceps"]
            root["exercises"] = library
        }
        try apply(ctx, edit: edit)
        let after = try counts(ctx)

        let second = try preview(ctx, edit: edit)
        #expect(!second.hasChanges(removingMissing: true))
        #expect(second.changedDays.isEmpty && second.addedDays.isEmpty && second.libraryLines.isEmpty)
        #expect(second.missingDays.isEmpty && second.dayOrder == nil)

        let message = try apply(ctx, edit: edit)
        #expect(try counts(ctx) == after)
        #expect(message == "Plan is already up to date")
    }

    @Test func seedThenSameFileHasNoChanges() throws {
        let ctx = try seededContext()
        let result = try preview(ctx)
        #expect(!result.hasChanges(removingMissing: true))
    }

    // MARK: Order

    @Test func tiedDaysSortByNameIgnoringCase() {
        let days = [
            PlanDay(name: "core", sortOrder: 1, notes: nil), PlanDay(name: "Arms", sortOrder: 2, notes: nil),
            PlanDay(name: "Delts", sortOrder: 1, notes: nil), PlanDay(name: "back", sortOrder: 1, notes: nil),
        ]
        #expect(PlanImporter.inPlanOrder(days).map(\.name) == ["back", "core", "Delts", "Arms"])
    }

    // MARK: Errors

    @Test func badFileChangesNothing() throws {
        let ctx = try seededContext()
        let before = try counts(ctx)
        let sampleBefore = try day("Pull", in: ctx).sortedExercises.map { ($0.id, $0.targetSets) }
        let read = try file { root in
            try editDay("Pull", in: &root) { day in
                var items = exercises(of: day)
                items[0]["targetSets"] = 9
                items[1]["exercise"] = "Zottman Curl"
                day["exercises"] = items
            }
            var days = try #require(root["planDays"] as? [[String: Any]])
            days.removeAll { $0["name"] as? String == "Legs" }
            root["planDays"] = days
        }
        #expect(throws: ImportError.self) {
            try PlanImporter.apply(read.file, source: read.source, removingMissingDays: true, context: ctx)
        }
        #expect(try counts(ctx) == before)
        let sampleAfter = try day("Pull", in: ctx).sortedExercises.map { ($0.id, $0.targetSets) }
        #expect(sampleAfter.map(\.0) == sampleBefore.map(\.0) && sampleAfter.map(\.1) == sampleBefore.map(\.1))
        #expect(!ctx.hasChanges)
    }

    // MARK: Seeding goes through apply

    @Test func seedStoresWhatPreviewCompares() throws {
        let ctx = try makeContext()
        let json = #"""
        {"version":1,
         "exercises":[
           {"name":" Lat Pulldown ","primaryMuscles":[" lats "],"equipment":"cable","isUnilateral":false,"defaultRestSeconds":90,"formCues":["Down"]}],
         "planDays":[{"name":" A ","sortOrder":2,"exercises":[
           {"exercise":"lat pulldown","targetSets":3,"repRangeLow":8,"repRangeHigh":12,"restSeconds":90,"notes":"  x "}]}]}
        """#
        try PlanImporter.seedIfEmpty(context: ctx, planData: Data(json.utf8))
        let read = try ImportFile.read(text: json)
        guard case let .plan(plan) = read.file else { Issue.record("not a plan"); return }
        let result = try PlanImporter.preview(plan, source: read.source, context: ctx)
        #expect(!result.hasChanges(removingMissing: true))
        #expect(try day("A", in: ctx).sortOrder == 2)
    }
}
