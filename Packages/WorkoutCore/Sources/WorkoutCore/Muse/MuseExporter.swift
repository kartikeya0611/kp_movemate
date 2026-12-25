import Foundation
import SwiftData

/// Turns the store into what is shared with Muse. It only reads: nothing is changed or saved.
///
/// The work runs off the main thread (`@concurrent`): an actor's own executor may run on the thread that
/// calls it, which would make the screen stutter. Every read uses a fresh `ModelContext`, so it sees the
/// last save and lets go of what it loaded.
@ModelActor
public actor MuseExporter {
    /// Workouts are read this many at a time, so a long history is never all in memory.
    private static let batchSize = 50

    /// For tests: told about each context that is read through, and how many workouts it loaded.
    @TaskLocal static var onRead: (@Sendable (ModelContext, Int) -> Void)?

    public func checklist() async throws -> ShareChecklist {
        try await Self.checklist(in: modelContainer)
    }

    /// The finished workouts with these ids, in the order asked for. Ids that are gone are left out.
    public func workouts(ids: [String]) async throws -> [SharedItem] {
        try await Self.workouts(ids: ids, in: modelContainer)
    }

    public func document(_ name: SharedDocument) async throws -> SharedItem {
        try await Self.document(name, in: modelContainer)
    }

    // MARK: Reading

    @concurrent
    private static func checklist(in container: ModelContainer) async throws -> ShareChecklist {
        var entries: [ShareChecklist.Entry] = []
        var offset = 0
        var count = 0
        repeat {
            try Task.checkCancellation()
            // Oldest first, so a workout finished meanwhile lands at the end and shifts nothing.
            var descriptor = FetchDescriptor<Workout>(
                predicate: #Predicate { $0.finishedAt != nil },
                sortBy: [SortDescriptor(\.startedAt), SortDescriptor(\.id)])
            descriptor.fetchLimit = batchSize
            descriptor.fetchOffset = offset
            descriptor.relationshipKeyPathsForPrefetching = [\.sets, \.exercises]
            count = try autoreleasepool {
                let context = ModelContext(container)
                let batch = try context.fetch(descriptor)
                for workout in batch {
                    let item = try item(for: workout)
                    entries.append(.init(id: item.id, fingerprint: item.fingerprint))
                }
                onRead?(context, batch.count)
                return batch.count
            }
            offset += count
        } while count == batchSize

        return ShareChecklist(
            workouts: entries.sorted { $0.id < $1.id },
            planFingerprint: try await document(.plan, in: container).fingerprint,
            bodyFingerprint: try await document(.body, in: container).fingerprint)
    }

    @concurrent
    private static func workouts(ids: [String], in container: ModelContainer) async throws -> [SharedItem] {
        let wanted = ids.compactMap { UUID(uuidString: $0) }
        var found: [String: SharedItem] = [:]
        for start in stride(from: 0, to: wanted.count, by: batchSize) {
            try Task.checkCancellation()
            let chunk = Array(wanted[start..<min(start + batchSize, wanted.count)])
            try autoreleasepool {
                let context = ModelContext(container)
                let batch = try context.fetch(FetchDescriptor<Workout>(
                    predicate: #Predicate { chunk.contains($0.id) && $0.finishedAt != nil }))
                for workout in batch {
                    let item = try item(for: workout)
                    found[item.id] = item
                }
                onRead?(context, batch.count)
            }
        }
        return ids.compactMap { found[$0] }
    }

    @concurrent
    private static func document(_ name: SharedDocument, in container: ModelContainer) async throws -> SharedItem {
        let context = ModelContext(container)
        let json = switch name {
        case .plan: try ShareFormat.json(try plan(in: context))
        case .body: try ShareFormat.json(try body(in: context))
        }
        onRead?(context, 0)
        return SharedItem(id: name.rawValue, startedAt: 0, fingerprint: ShareFormat.fingerprint(of: json), json: json)
    }

    // MARK: Workouts

    private static func item(for workout: Workout) throws -> SharedItem {
        let json = try ShareFormat.json(sharedWorkout(workout))
        return SharedItem(
            id: workout.id.uuidString,
            startedAt: Int(workout.startedAt.timeIntervalSince1970),
            fingerprint: ShareFormat.fingerprint(of: json),
            json: json)
    }

    private static func sharedWorkout(_ workout: Workout) -> SharedWorkout {
        let notes = ordered(workout.exercises.compactMap { slot -> (Int, String, String)? in
            guard let text = unlessBlank(slot.notes) else { return nil }
            return (slot.sortOrder, slot.exercise?.name ?? unknownExercise, text)
        }) { ($0.0, $0.1) < ($1.0, $1.1) }
            .map { SharedWorkout.ExerciseNote(exercise: $0.1, text: $0.2) }

        // Exercise order, then row order; the rest only settles ties, so fetch order never shows.
        let rows = ordered(workout.sets.filter(\.isCompleted).map { set in
            (slot: set.workoutExercise?.sortOrder ?? .max, row: set.rowOrder, shared: sharedRow(set))
        }) {
            ($0.slot, $0.shared.exercise, $0.row, $0.shared.setIndex, $0.shared.side?.rawValue ?? "")
                < ($1.slot, $1.shared.exercise, $1.row, $1.shared.setIndex, $1.shared.side?.rawValue ?? "")
        }
            .map(\.shared)

        return SharedWorkout(
            date: day(workout.startedAt),
            title: workout.title,
            planDay: workout.planDay?.name,
            durationMin: workout.durationMinutes,
            source: workout.source,
            notes: workout.notes.flatMap(unlessBlank),
            exerciseNotes: notes.isEmpty ? nil : notes,
            sets: rows)
    }

    private static func sharedRow(_ set: WorkoutSet) -> SharedWorkout.Row {
        let exercise = set.exercise ?? set.workoutExercise?.exercise
        return SharedWorkout.Row(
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
            inclineLevel: set.inclinePercent)
    }

    // MARK: Documents

    /// The plan in the format Muse writes it in, with the whole exercise library.
    private static func plan(in context: ModelContext) throws -> PlanFile {
        let library = try context.fetch(FetchDescriptor<Exercise>()).map { exercise in
            ExerciseDTO(
                name: exercise.name,
                primaryMuscles: exercise.primaryMuscles,
                equipment: exercise.equipment,
                isUnilateral: exercise.isUnilateral,
                defaultRestSeconds: exercise.defaultRestSeconds,
                formCues: exercise.formCues)
        }
        let days = try context.fetch(FetchDescriptor<PlanDay>()).map { day in
            let rows = day.exercises.compactMap { planned -> (order: Int, row: PlanExerciseDTO)? in
                guard let name = planned.exercise?.name else { return nil }
                return (planned.sortOrder, PlanExerciseDTO(
                    exercise: name,
                    targetSets: planned.targetSets,
                    repRangeLow: planned.repRangeLow,
                    repRangeHigh: planned.repRangeHigh,
                    restSeconds: planned.restSeconds,
                    notes: planned.notes.isEmpty ? nil : planned.notes,
                    supersetGroup: planned.supersetGroup))
            }
            return PlanDayDTO(
                name: day.name,
                sortOrder: day.sortOrder,
                notes: day.notes.flatMap { $0.isEmpty ? nil : $0 },
                exercises: ordered(rows) { ($0.order, $0.row.exercise) < ($1.order, $1.row.exercise) }.map(\.row))
        }
        return PlanFile(
            version: ImportFile.supportedVersion,
            exercises: ordered(library) { (NameKey.key($0.name), $0.name) < (NameKey.key($1.name), $1.name) },
            planDays: ordered(days) { ($0.sortOrder, NameKey.key($0.name)) < ($1.sortOrder, NameKey.key($1.name)) })
    }

    /// Newest first.
    private static func body(in context: ModelContext) throws -> [SharedBodyEntry] {
        let entries = try context.fetch(FetchDescriptor<BodyMetric>()).map { metric in
            (at: metric.measuredAt, shared: SharedBodyEntry(
                date: day(metric.measuredAt), weightKg: rounded(metric.weightKg), waistCm: metric.waistCm))
        }
        return ordered(entries) { $0.at > $1.at }.map(\.shared)
    }

    // MARK: Values

    private static let unknownExercise = "Unknown exercise"

    /// Sorted by `precedes`; items it can't tell apart are ordered by their whole content (they must be
    /// plain values), so the result never depends on the order they were fetched in.
    private static func ordered<Item>(_ items: [Item], by precedes: (Item, Item) -> Bool) -> [Item] {
        items
            .map { (item: $0, content: String(describing: $0)) }
            .sorted { precedes($0.item, $1.item) || (!precedes($1.item, $0.item) && $0.content < $1.content) }
            .map(\.item)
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
