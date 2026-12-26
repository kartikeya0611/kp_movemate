import Foundation
import SwiftData

/// Turns the store into what is shared with Muse. It only reads: nothing is changed or saved.
///
/// **Reading happens on the main actor, and this relies on every save and delete in the app being there
/// too.** Following a relationship of a model that another context has deleted stops the app with a
/// fatal error that can't be caught. So the store is read in small synchronous slices on the main actor:
/// each makes a fresh `ModelContext`, fetches, and copies what it needs into plain values, with no
/// `await` inside, so no delete can happen in the middle of it. No model leaves its slice. A save or
/// delete made off the main actor would bring the crash back.
///
/// Sorting, JSON encoding and hashing work on the copies, off the main thread (`@concurrent`), and
/// the main actor is free between slices.
public struct MuseExporter: Sendable {
    /// Workouts copied in one slice. With 25 sets each, a slice of 2 takes about 4 ms on the main actor in a
    /// release build on a Mac (5 take 9 ms); bigger ones leave a slower iPhone too little of its frame.
    static let sliceSize = 2

    /// For tests: called inside each slice with its context and the number of workouts it fetched.
    @TaskLocal static var onRead: (@Sendable (ModelContext, Int) -> Void)?
    /// For tests: called on the main actor after each slice, with the time the slice took.
    @TaskLocal static var onSliceEnd: (@MainActor @Sendable (Duration) -> Void)?
    /// For tests: called wherever copied values are turned into JSON.
    @TaskLocal static var onEncode: (@Sendable () -> Void)?

    private let modelContainer: ModelContainer

    public init(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
    }

    @concurrent
    public func checklist() async throws -> ShareChecklist {
        // The ids are read first: unlike an offset, they still point at the same workouts after a delete.
        let ids = try await Self.finishedWorkouts(in: modelContainer)
        var entries: [ShareChecklist.Entry] = []
        try await forEachWorkout(ids) { item in
            entries.append(.init(id: item.id, fingerprint: item.fingerprint))
        }
        return ShareChecklist(
            workouts: entries.sorted { $0.id < $1.id },
            planFingerprint: try await document(.plan).fingerprint,
            bodyFingerprint: try await document(.body).fingerprint)
    }

    /// The finished workouts with these ids, in the order asked for. Ids that are gone are left out.
    @concurrent
    public func workouts(ids: [String]) async throws -> [SharedItem] {
        let wanted = ids.compactMap { UUID(uuidString: $0) }
        var found: [String: SharedItem] = [:]
        try await forEachWorkout(try await Self.finishedWorkouts(wanted, in: modelContainer)) { found[$0.id] = $0 }
        return ids.compactMap { found[$0] }
    }

    @concurrent
    public func document(_ name: SharedDocument) async throws -> SharedItem {
        let json: String
        switch name {
        case .plan: json = try Self.json(plan: try await Self.copyPlan(in: modelContainer))
        case .body: json = try Self.json(body: try await Self.copyBody(in: modelContainer))
        }
        return SharedItem(id: name.rawValue, startedAt: 0, fingerprint: ShareFormat.fingerprint(of: json), json: json)
    }

    /// Copies these workouts a slice at a time, and encodes each slice before the next.
    @concurrent
    private func forEachWorkout(_ ids: [PersistentIdentifier], _ body: (SharedItem) -> Void) async throws {
        for start in stride(from: 0, to: ids.count, by: Self.sliceSize) {
            try Task.checkCancellation()
            let slice = Array(ids[start..<min(start + Self.sliceSize, ids.count)])
            for copy in try await Self.copyWorkouts(slice, in: modelContainer) {
                body(try Self.item(for: copy))
            }
        }
    }

    // MARK: Reading (main actor)

    /// Runs `read` on a fresh context. It is synchronous, so nothing else runs on the main actor meanwhile,
    /// and it must return plain values only.
    @MainActor
    private static func slice<Value: Sendable>(
        of container: ModelContainer, _ read: (ModelContext) throws -> Value
    ) throws -> Value {
        let clock = ContinuousClock()
        let start = clock.now
        // The pool lets go of the context and its models before the slice ends.
        let value = try autoreleasepool { try read(ModelContext(container)) }
        onSliceEnd?(start.duration(to: clock.now))
        return value
    }

    /// The finished workouts, oldest first: all of them, or those among `wanted`. Listing identifiers
    /// loads no models, so it stays short however long the history is.
    @MainActor
    private static func finishedWorkouts(
        _ wanted: [UUID]? = nil, in container: ModelContainer
    ) throws -> [PersistentIdentifier] {
        try slice(of: container) { context in
            var descriptor = FetchDescriptor<Workout>(sortBy: [SortDescriptor(\.startedAt)])
            if let wanted {
                descriptor.predicate = #Predicate { wanted.contains($0.id) && $0.finishedAt != nil }
            } else {
                descriptor.predicate = #Predicate { $0.finishedAt != nil }
            }
            descriptor.includePendingChanges = false   // needed to sort identifiers; nothing is pending
            let ids = try context.fetchIdentifiers(descriptor)
            onRead?(context, 0)
            return ids
        }
    }

    @MainActor
    private static func copyWorkouts(
        _ ids: [PersistentIdentifier], in container: ModelContainer
    ) throws -> [WorkoutCopy] {
        try slice(of: container) { context in
            var descriptor = FetchDescriptor<Workout>(
                predicate: #Predicate { ids.contains($0.persistentModelID) && $0.finishedAt != nil })
            descriptor.relationshipKeyPathsForPrefetching = [\.sets, \.exercises]
            let workouts = try context.fetch(descriptor)
            let copies = workouts.map(copy)
            onRead?(context, workouts.count)
            return copies
        }
    }

    @MainActor
    private static func copy(_ workout: Workout) -> WorkoutCopy {
        WorkoutCopy(
            id: workout.id,
            startedAt: workout.startedAt,
            title: workout.title,
            planDay: workout.planDay?.name,
            durationMin: workout.durationMinutes,
            source: workout.source,
            notes: workout.notes,
            exerciseNotes: workout.exercises.map {
                .init(order: $0.sortOrder, exercise: $0.exercise?.name ?? unknownExercise, text: $0.notes)
            },
            sets: workout.sets.filter(\.isCompleted).map(copy))
    }

    @MainActor
    private static func copy(_ set: WorkoutSet) -> WorkoutCopy.Set {
        let exercise = set.exercise ?? set.workoutExercise?.exercise
        return WorkoutCopy.Set(
            slotOrder: set.workoutExercise?.sortOrder ?? .max,
            rowOrder: set.rowOrder,
            row: SharedWorkout.Row(
                exercise: exercise?.name ?? unknownExercise,
                setIndex: set.setIndex,
                setType: set.setType == .normal ? nil : set.setType,
                isCardio: exercise?.kind == .cardio,
                weightKg: set.weightKg.map(rounded),
                reps: set.reps,
                side: set.side,
                restSeconds: set.actualRestSeconds,
                durationMin: set.durationMinutes,
                speedKmh: set.speedKmh,
                inclineLevel: set.inclinePercent))
    }

    /// The plan in the format Muse writes it in, with the whole exercise library, not yet in order.
    @MainActor
    private static func copyPlan(in container: ModelContainer) throws -> PlanCopy {
        try slice(of: container) { context in
            let library = try context.fetch(FetchDescriptor<Exercise>()).map { exercise in
                ExerciseDTO(
                    name: exercise.name,
                    primaryMuscles: exercise.primaryMuscles,
                    equipment: exercise.equipment,
                    isUnilateral: exercise.isUnilateral,
                    defaultRestSeconds: exercise.defaultRestSeconds,
                    formCues: exercise.formCues)
            }
            var descriptor = FetchDescriptor<PlanDay>()
            descriptor.relationshipKeyPathsForPrefetching = [\.exercises]
            let days = try context.fetch(descriptor).map { day in
                PlanCopy.Day(
                    name: day.name,
                    sortOrder: day.sortOrder,
                    notes: day.notes,
                    rows: day.exercises.compactMap { planned in
                        guard let name = planned.exercise?.name else { return nil }
                        return PlanCopy.Row(order: planned.sortOrder, exercise: PlanExerciseDTO(
                            exercise: name,
                            targetSets: planned.targetSets,
                            repRangeLow: planned.repRangeLow,
                            repRangeHigh: planned.repRangeHigh,
                            restSeconds: planned.restSeconds,
                            notes: planned.notes.isEmpty ? nil : planned.notes,
                            supersetGroup: planned.supersetGroup))
                    })
            }
            onRead?(context, 0)
            return PlanCopy(library: library, days: days)
        }
    }

    @MainActor
    private static func copyBody(in container: ModelContainer) throws -> [BodyCopy] {
        try slice(of: container) { context in
            let entries = try context.fetch(FetchDescriptor<BodyMetric>()).map {
                BodyCopy(measuredAt: $0.measuredAt, weightKg: $0.weightKg, waistCm: $0.waistCm)
            }
            onRead?(context, 0)
            return entries
        }
    }

    // MARK: Encoding (off the main thread)

    private static func item(for workout: WorkoutCopy) throws -> SharedItem {
        onEncode?()
        let json = try ShareFormat.json(shared(workout))
        let startedAt = Int(workout.startedAt.timeIntervalSince1970)
        return SharedItem(
            id: workout.id.uuidString,
            startedAt: startedAt,
            // The start time is sent beside the JSON, which only has the day, so it is fingerprinted too.
            fingerprint: ShareFormat.fingerprint(of: "\(startedAt)\n\(json)"),
            json: json)
    }

    private static func shared(_ workout: WorkoutCopy) -> SharedWorkout {
        let notes = ordered(workout.exerciseNotes.filter { unlessBlank($0.text) != nil }) {
            ($0.order, $0.exercise) < ($1.order, $1.exercise)
        }.map { SharedWorkout.ExerciseNote(exercise: $0.exercise, text: $0.text) }

        // Exercise order, then row order; the rest only settles ties, so fetch order never shows.
        let rows = ordered(workout.sets) {
            ($0.slotOrder, $0.row.exercise, $0.rowOrder, $0.row.setIndex, $0.row.side?.rawValue ?? "")
                < ($1.slotOrder, $1.row.exercise, $1.rowOrder, $1.row.setIndex, $1.row.side?.rawValue ?? "")
        }.map(\.row)

        return SharedWorkout(
            date: day(workout.startedAt),
            title: workout.title,
            planDay: workout.planDay,
            durationMin: workout.durationMin,
            source: workout.source,
            notes: workout.notes.flatMap(unlessBlank),
            exerciseNotes: notes.isEmpty ? nil : notes,
            sets: rows)
    }

    private static func json(plan: PlanCopy) throws -> String {
        onEncode?()
        let days = plan.days.map { day in
            PlanDayDTO(
                name: day.name,
                sortOrder: day.sortOrder,
                notes: day.notes.flatMap { $0.isEmpty ? nil : $0 },
                exercises: ordered(day.rows) { ($0.order, $0.exercise.exercise) < ($1.order, $1.exercise.exercise) }
                    .map(\.exercise))
        }
        return try ShareFormat.json(PlanFile(
            version: ImportFile.supportedVersion,
            exercises: ordered(plan.library) { (NameKey.key($0.name), $0.name) < (NameKey.key($1.name), $1.name) },
            planDays: ordered(days) { ($0.sortOrder, NameKey.key($0.name)) < ($1.sortOrder, NameKey.key($1.name)) }))
    }

    /// Newest first.
    private static func json(body: [BodyCopy]) throws -> String {
        onEncode?()
        return try ShareFormat.json(ordered(body) { $0.measuredAt > $1.measuredAt }.map {
            SharedBodyEntry(date: day($0.measuredAt), weightKg: rounded($0.weightKg), waistCm: $0.waistCm)
        })
    }

    // MARK: Values

    private static let unknownExercise = "Unknown exercise"

    /// Sorted by `precedes`; items it can't tell apart are ordered by their whole content (they are plain
    /// values), so the result never depends on the order they were fetched in.
    private static func ordered<Item>(_ items: [Item], by precedes: (Item, Item) -> Bool) -> [Item] {
        items.sorted {
            if precedes($0, $1) { return true }
            if precedes($1, $0) { return false }
            return String(describing: $0) < String(describing: $1)
        }
    }

    /// The local calendar day, as `yyyy-MM-dd` in the Gregorian calendar whatever the phone's settings.
    private static func day(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
    }

    /// To 3 decimals, so weights that are equal on screen are written the same.
    private static func rounded(_ kg: Double) -> Double {
        (kg * 1000).rounded() / 1000
    }

    private static func unlessBlank(_ text: String) -> String? {
        NameKey.trimmed(text).isEmpty ? nil : text
    }
}

// MARK: - Copies

// What a slice takes out of the store: plain values, safe to use after the models are gone.

private struct WorkoutCopy: Sendable {
    struct Note: Sendable {
        let order: Int
        let exercise: String
        let text: String
    }

    struct Set: Sendable {
        let slotOrder: Int
        let rowOrder: Int
        let row: SharedWorkout.Row
    }

    let id: UUID
    let startedAt: Date
    let title: String
    let planDay: String?
    let durationMin: Int?
    let source: WorkoutSource
    let notes: String?
    let exerciseNotes: [Note]
    let sets: [Set]
}

private struct PlanCopy: Sendable {
    struct Row: Sendable {
        let order: Int
        let exercise: PlanExerciseDTO
    }

    struct Day: Sendable {
        let name: String
        let sortOrder: Int
        let notes: String?
        let rows: [Row]
    }

    let library: [ExerciseDTO]
    let days: [Day]
}

private struct BodyCopy: Sendable {
    let measuredAt: Date
    let weightKg: Double
    let waistCm: Double?
}
