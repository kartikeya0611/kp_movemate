import Foundation
import SwiftData
@testable import WorkoutCore

/// The real seed plan from the repo (`data/seed/plan.json`), read in place.
func seedPlanData() throws -> Data {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { url.deleteLastPathComponent() }
    return try Data(contentsOf: url.appending(path: "data/seed/plan.json"))
}

/// The real exercise guides from the repo (`data/exercise-guides.json`), read in place.
func exerciseGuidesData() throws -> Data {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { url.deleteLastPathComponent() }
    return try Data(contentsOf: url.appending(path: "data/exercise-guides.json"))
}

/// The real list of what each exercise trains (`data/exercise-muscles.json`), read in place.
func exerciseMusclesData() throws -> Data {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { url.deleteLastPathComponent() }
    return try Data(contentsOf: url.appending(path: "data/exercise-muscles.json"))
}

/// The real shapes of the body (`data/body-drawing.json`), read in place.
func bodyDrawingData() throws -> Data {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { url.deleteLastPathComponent() }
    return try Data(contentsOf: url.appending(path: "data/body-drawing.json"))
}

/// A fresh in-memory store with the full app schema.
@MainActor
func makeContext() throws -> ModelContext {
    ModelContext(try WorkoutStore.makeContainer(inMemory: true))
}

/// A made-up exercise in the library.
@MainActor
func makeExercise(_ name: String, muscles: [String] = ["chest"], in ctx: ModelContext) -> Exercise {
    let exercise = Exercise(
        name: name, primaryMuscles: muscles, equipment: "cable",
        formCues: [], isUnilateral: false, defaultRestSeconds: 90
    )
    ctx.insert(exercise)
    return exercise
}

/// Gives `body` the URL of a store file that doesn't exist yet, and removes its folder afterwards.
@MainActor
func withTemporaryStore(_ body: (URL) throws -> Void) throws {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try body(folder.appending(path: "test.store"))
}

/// Logs one workout with one exercise slot and the given completed sets `(setIndex, side, type, kg, reps)`.
/// Every set is linked to both the workout and its exercise slot, like the app does.
@MainActor
@discardableResult
func logWorkout(
    _ ctx: ModelContext,
    exercise: Exercise,
    startedAt: Date,
    sets: [(Int, Side?, SetType, Double?, Int?)],
    finished: Bool = true
) -> Workout {
    let workout = Workout(
        planDay: nil,
        title: "Test",
        startedAt: startedAt,
        finishedAt: finished ? startedAt.addingTimeInterval(3600) : nil,
        source: .app
    )
    ctx.insert(workout)
    let item = WorkoutExercise(
        exercise: exercise, sortOrder: 0, targetSets: sets.count,
        repRangeLow: nil, repRangeHigh: nil, restSeconds: 90, notes: ""
    )
    ctx.insert(item)
    item.workout = workout
    for (order, spec) in sets.enumerated() {
        let set = WorkoutSet(
            exercise: exercise, setIndex: spec.0, setType: spec.2,
            weightKg: spec.3, reps: spec.4, side: spec.1, completedAt: startedAt
        )
        set.rowOrder = order
        ctx.insert(set)
        set.workout = workout
        set.workoutExercise = item
    }
    return workout
}

/// Ticks `set` after filling in the values a tick needs when the row is blank
/// (10 reps for strength, 15 minutes for cardio), for tests that are about something else.
@MainActor
@discardableResult
func tickFilled(_ set: WorkoutSet, at date: Date, in ctx: ModelContext) throws -> Int? {
    if set.exercise?.kind == .cardio {
        if set.durationMinutes == nil { set.durationMinutes = 15 }
    } else if set.reps == nil {
        set.reps = 10
    }
    return try WorkoutSession.tick(set, at: date, in: ctx)
}

/// Stands in for the phone's rest countdown and remembers what it was told.
@MainActor
final class FakeRest: RestHolding {
    var timer: RestTimer?
    private(set) var replaceCount = 0
    /// Runs inside `replace`, like the real one telling `PhoneSync` that the rest changed.
    var onReplace: @MainActor () -> Void = {}

    func replace(with timer: RestTimer?) {
        self.timer = timer
        replaceCount += 1
        onReplace()
    }
}

/// Settings kept in memory. A real throwaway suite leaves a file in ~/Library/Preferences for every test.
final class InMemoryDefaults: UserDefaults, @unchecked Sendable {
    private var values: [String: Any] = [:]
    /// Called just before and just after every write, for tests about the app being closed at that moment.
    var onWrite: () -> Void = {}

    /// The same values in a new store.
    func copy() -> InMemoryDefaults {
        let copy = InMemoryDefaults()
        copy.values = values
        return copy
    }

    private func write(_ value: Any?, _ key: String) {
        onWrite()
        values[key] = value
        onWrite()
    }

    override func data(forKey defaultName: String) -> Data? { values[defaultName] as? Data }
    override func bool(forKey defaultName: String) -> Bool { values[defaultName] as? Bool ?? false }
    override func set(_ value: Any?, forKey defaultName: String) { write(value, defaultName) }
    override func set(_ value: Bool, forKey defaultName: String) { write(value, defaultName) }
    override func removeObject(forKey defaultName: String) { write(nil, defaultName) }
}

/// Remembers what one of the phone's end notifications ("Rest over", "Walk done") was told.
@MainActor
final class FakeNotifications: RestNotifying {
    /// When the pending notification will fire, or nil if there is none.
    private(set) var pendingAt: Date?
    private(set) var title: String?
    private(set) var body: String?
    private(set) var scheduleCount = 0
    private(set) var cancelCount = 0
    private(set) var permissionCount = 0
    /// Hears of every schedule and cancel, after it was carried out.
    var onCall: (AlertStep) -> Void = { _ in }

    func requestAuthorizationIfNeeded() { permissionCount += 1 }

    func schedule(after interval: TimeInterval, title: String, body: String) {
        pendingAt = Date.now.addingTimeInterval(interval)
        self.title = title
        self.body = body
        scheduleCount += 1
        onCall(.notify)
    }

    func cancel() {
        pendingAt = nil
        cancelCount += 1
        onCall(.cancel)
    }
}

/// Remembers which "Rest over" alerts the Watch asked for.
@MainActor
final class FakeAlerts: RestAlerting {
    enum Call: Equatable {
        case schedule(Date, String)
        case cancel
    }

    private(set) var calls: [Call] = []

    func schedule(at date: Date, body: String) { calls.append(.schedule(date, body)) }
    func cancel() { calls.append(.cancel) }
}

extension WatchStore {
    /// Ticks the set the user would tap: the one to do now, even if a rest screen covers it.
    func tickCurrentSet(now: Date) {
        switch screen(at: now) {
        case let .set(current, _), let .rest(_, current?): tick(current.row.id, now: now)
        case .rest, .allDone, .noWorkout: tick(UUID(), now: now)
        }
    }

    /// Turns the Crown for the set to do now, even if a rest screen covers it.
    func turnCurrentSet(_ field: ValueField, steps: Int, now: Date) {
        switch screen(at: now) {
        case let .set(current, _), let .rest(_, current?): turn(field, steps: steps, for: current.row.id, now: now)
        case .rest, .allDone, .noWorkout: turn(field, steps: steps, for: UUID(), now: now)
        }
    }
}
