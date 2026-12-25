import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

/// A small made-up plan for the Muse tests: Pull (Lat Pulldown, Cable Row), Legs (Leg Press) and Upper (Cable Row).
@MainActor
struct MuseStore {
    let ctx: ModelContext
    let memory: MuseMemory
    let defaults: InMemoryDefaults

    /// Opens a store that already has a plan, as after a restart.
    init(reopening context: ModelContext, defaults: InMemoryDefaults) {
        ctx = context
        self.defaults = defaults
        memory = MuseMemory(defaults: defaults)
    }

    init(context: ModelContext? = nil) throws {
        self.init(reopening: try context ?? makeContext(), defaults: InMemoryDefaults())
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

/// What is on disk if the app is closed at some moment: a copy of the store files and of the settings.
@MainActor
struct Kill {
    let storeURL: URL
    let defaults: InMemoryDefaults
    /// The plan in the store at that moment.
    let picture: PlanPicture

    /// Starts the app again from this moment, with the plan step that was cut off settled as at launch.
    func restart(settling: Bool = true) throws -> MuseStore {
        let context = ModelContext(try WorkoutStore.makeContainer(url: storeURL))
        let store = MuseStore(reopening: context, defaults: defaults.copy())
        if settling { try MusePlanUpdater.settleCutOff(in: store.ctx, memory: store.memory) }
        return store
    }
}

/// Runs `step` and returns every moment around its writes to the settings, in order: before each write and after it.
/// A save of the plan falls between two of them, so each side of it is there as well.
/// `folder` is where the copies go; `store` must be on disk at `url`.
@MainActor
func kills(during step: () throws -> Void, of store: MuseStore, at url: URL, copiesIn folder: URL) throws -> [Kill] {
    var kills: [Kill] = []
    var failure: (any Error)?
    store.defaults.onWrite = {
        MainActor.assumeIsolated {
            do {
                let copy = folder.appending(path: UUID().uuidString)
                try FileManager.default.createDirectory(at: copy, withIntermediateDirectories: true)
                for file in try FileManager.default.contentsOfDirectory(
                    at: url.deletingLastPathComponent(), includingPropertiesForKeys: nil
                ) where file.lastPathComponent.hasPrefix(url.lastPathComponent) {
                    try FileManager.default.copyItem(at: file, to: copy.appending(path: file.lastPathComponent))
                }
                let copyURL = copy.appending(path: url.lastPathComponent)
                let picture = try PlanPicture.take(in: ModelContext(try WorkoutStore.makeContainer(url: copyURL)))
                kills.append(Kill(storeURL: copyURL, defaults: store.defaults.copy(), picture: picture))
            } catch {
                failure = error
            }
        }
    }
    defer { store.defaults.onWrite = {} }
    try step()
    if let failure { throw failure }
    return kills
}

/// Gives `body` a `MuseStore` on disk and a function that returns the moments the app could be closed during a step.
@MainActor
func withKillableStore(
    _ body: (_ store: MuseStore, _ url: URL, _ kills: (_ step: () throws -> Void) throws -> [Kill]) throws -> Void
) throws {
    try withTemporaryStore { url in
        let copies = url.deletingLastPathComponent().appending(path: "copies")
        let store = try MuseStore(context: ModelContext(try WorkoutStore.makeContainer(url: url)))
        try body(store, url) { try kills(during: $0, of: store, at: url, copiesIn: copies) }
    }
}

extension [Kill] {
    /// The note is written, the plan isn't changed yet.
    @MainActor var beforeSave: Kill {
        get throws {
            let start = try #require(first).picture
            return try #require(last { $0.picture == start })
        }
    }

    /// The plan is changed, nothing about it is recorded yet.
    @MainActor var afterSave: Kill {
        get throws {
            let start = try #require(first).picture
            return try #require(first { $0.picture != start })
        }
    }
}
