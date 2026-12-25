import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

/// A small made-up plan for the Muse tests: Pull (Lat Pulldown, Cable Row), Legs (Leg Press) and Upper (Cable Row).
@MainActor
struct MuseStore {
    let ctx: ModelContext
    let memory: MuseMemory
    let defaults: UserDefaults

    init(context: ModelContext? = nil) throws {
        ctx = try context ?? makeContext()
        defaults = InMemoryDefaults()
        memory = MuseMemory(defaults: defaults)
        let pulldown = makeExercise("Lat Pulldown", muscles: ["back"], in: ctx)
        let cableRow = makeExercise("Cable Row", muscles: ["back"], in: ctx)
        let legPress = makeExercise("Leg Press", muscles: ["quads"], in: ctx)
        pulldown.demoVideoName = "pulldown-clip"
        addDay("Pull", order: 1, [pulldown, cableRow]).notes = "Heavy"
        addDay("Legs", order: 2, [legPress])
        addDay("Upper", order: 3, [cableRow])
        try ctx.save()
    }

    @discardableResult
    func addDay(_ name: String, order: Int, _ exercises: [Exercise]) -> PlanDay {
        let day = PlanDay(name: name, sortOrder: order, notes: nil)
        ctx.insert(day)
        for (index, exercise) in exercises.enumerated() {
            let row = PlanExercise(
                exercise: exercise, sortOrder: index, targetSets: 3, repRangeLow: 8, repRangeHigh: 12,
                restSeconds: 90, notes: "Row \(index)", supersetGroup: index)
            ctx.insert(row)
            row.planDay = day
        }
        return day
    }

    func picture() throws -> PlanPicture { try PlanPicture.take(in: ctx) }

    func days() throws -> [PlanDay] { PlanImporter.inPlanOrder(try ctx.fetch(FetchDescriptor<PlanDay>())) }
    func day(_ name: String) throws -> PlanDay { try #require(try days().first { $0.name == name }) }
    func library() throws -> [Exercise] { try ctx.fetch(FetchDescriptor<Exercise>()) }
    func exercise(_ name: String) throws -> Exercise { try #require(try library().first { $0.name == name }) }

    @discardableResult
    func logWorkout(from name: String, of exercise: String, finished: Bool = true) throws -> Workout {
        let workout = WorkoutCoreTests.logWorkout(
            ctx, exercise: try self.exercise(exercise), startedAt: Date(timeIntervalSince1970: 1_770_000_000),
            sets: [(0, nil, .normal, 40, 10), (1, nil, .normal, 40, 9)], finished: finished)
        workout.planDay = try day(name)
        workout.title = name
        try ctx.save()
        return workout
    }

    func apply(_ plans: WaitingPlan...) throws {
        try MusePlanUpdater.apply(plans, in: ctx, memory: memory)
    }

    func undo() throws { try MusePlanUpdater.undo(in: ctx, memory: memory) }
}

/// A plan as the inbox hands it over. `minute` is when it arrived.
/// `days` are `(name, exercise, sets)`; `newExercises` are listed in the plan's library.
func musePlan(
    _ receipt: String, minute: Int = 0, days: [(name: String, exercise: String, sets: Int)] = [],
    order: Int = 1, newExercises: [String] = [], removeDays: [String] = []
) throws -> WaitingPlan {
    let root: [String: Any] = [
        "version": 1,
        "exercises": newExercises.map {
            ["name": $0, "primaryMuscles": ["back"], "equipment": "machine", "isUnilateral": false,
             "defaultRestSeconds": 60, "formCues": ["Slow"]] as [String: Any]
        },
        "planDays": days.map { day in
            ["name": day.name, "sortOrder": order, "notes": NSNull(), "exercises": [
                ["exercise": day.exercise, "targetSets": day.sets, "repRangeLow": 8, "repRangeHigh": 12,
                 "restSeconds": 90, "notes": "", "supersetGroup": NSNull()] as [String: Any]]] as [String: Any]
        },
        "removeDays": removeDays,
    ]
    let json = String(decoding: try JSONSerialization.data(withJSONObject: root), as: UTF8.self)
    return WaitingPlan(receipt: receipt, receivedAt: Date(timeIntervalSince1970: 1_780_000_000 + Double(minute) * 60), json: json)
}

/// Opens an existing store so that every save fails.
@MainActor
func makeReadOnlyContext(url: URL) throws -> ModelContext {
    let schema = Schema(versionedSchema: WorkoutSchemaV2.self)
    return ModelContext(try ModelContainer(
        for: schema, configurations: ModelConfiguration(schema: schema, url: url, allowsSave: false)))
}
