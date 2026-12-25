import Foundation
import SwiftData

/// The whole plan and exercise library at one moment, as plain values, so an update from Muse can be undone.
///
/// Everything is sorted, so two pictures of the same plan are equal. `Exercise.demoVideoName` isn't in it:
/// no plan ever changes it, and restoring leaves it alone.
public struct PlanPicture: Codable, Equatable, Sendable {
    struct Row: Codable, Equatable, Sendable {
        var id: UUID
        var exerciseID: UUID?
        var sortOrder: Int
        var targetSets: Int
        var repRangeLow: Int?
        var repRangeHigh: Int?
        var restSeconds: Int
        var notes: String
        var supersetGroup: Int?
    }

    struct Day: Codable, Equatable, Sendable {
        var id: UUID
        var name: String
        var sortOrder: Int
        var notes: String?
        var rows: [Row]
        /// The workouts linked to this day.
        var workoutIDs: [UUID]
    }

    struct LibraryExercise: Codable, Equatable, Sendable {
        var id: UUID
        var name: String
        var primaryMuscles: [String]
        var equipment: String
        var formCues: [String]
        var isUnilateral: Bool
        var defaultRestSeconds: Int
    }

    var days: [Day]
    var exercises: [LibraryExercise]

    // MARK: Taking

    @MainActor
    public static func take(in context: ModelContext) throws -> PlanPicture {
        // `Workout.planDay` has no inverse, so the links are collected from the workouts' side.
        var workoutIDs: [UUID: [UUID]] = [:]
        for workout in try context.fetch(FetchDescriptor<Workout>()) {
            if let dayID = workout.planDay?.id { workoutIDs[dayID, default: []].append(workout.id) }
        }
        let days = try context.fetch(FetchDescriptor<PlanDay>()).map { day in
            Day(
                id: day.id, name: day.name, sortOrder: day.sortOrder, notes: day.notes,
                rows: day.exercises.map(Row.init).sorted { ($0.sortOrder, $0.id) < ($1.sortOrder, $1.id) },
                workoutIDs: (workoutIDs[day.id] ?? []).sorted())
        }
        let exercises = try context.fetch(FetchDescriptor<Exercise>()).map(LibraryExercise.init)
        return PlanPicture(days: days.sorted { $0.id < $1.id }, exercises: exercises.sorted { $0.id < $1.id })
    }

    // MARK: Restoring

    /// Puts the plan and the library back as they are in this picture, saving once. If anything fails, the
    /// store is rolled back to what it was before the call.
    ///
    /// Days, their rows and exercises are changed in place, so workouts keep their links; missing ones are made
    /// again with the same `id`. Days that aren't in the picture are deleted, and so are exercises that aren't,
    /// unless something logged uses them. Of a workout, only the link to its plan day is ever changed.
    @MainActor
    public func restore(in context: ModelContext) throws {
        try PlanEditor.saveOrRollback(in: context) {
            // Everything is read before the first change, so no fetch sees half of it.
            let storedExercises = try context.fetch(FetchDescriptor<Exercise>())
            let storedDays = try context.fetch(FetchDescriptor<PlanDay>())
            let workouts = try context.fetch(FetchDescriptor<Workout>())
            let usedIDs = try Self.exerciseIDsUsedOutsideThePlan(in: context)

            var exercisesByID = Dictionary(storedExercises.map { ($0.id, $0) }) { first, _ in first }
            for item in exercises {
                if let existing = exercisesByID[item.id] {
                    item.write(to: existing)
                } else {
                    exercisesByID[item.id] = item.insertNew(in: context)
                }
            }

            var daysByID = Dictionary(storedDays.map { ($0.id, $0) }) { first, _ in first }
            for item in days {
                let day = daysByID[item.id] ?? item.insertNew(in: context)
                daysByID[item.id] = day
                item.write(to: day, exercises: exercisesByID, in: context)
            }

            let keptDayIDs = Set(days.map(\.id))
            for day in storedDays where !keptDayIDs.contains(day.id) {
                PlanEditor.removeDay(day, workouts: workouts, in: context)
            }

            let workoutsByID = Dictionary(workouts.map { ($0.id, $0) }) { first, _ in first }
            for item in days {
                for case let workout? in item.workoutIDs.map({ workoutsByID[$0] }) where workout.planDay?.id != item.id {
                    workout.planDay = daysByID[item.id]
                }
            }

            let keptExerciseIDs = Set(exercises.map(\.id)).union(usedIDs)
            for exercise in storedExercises where !keptExerciseIDs.contains(exercise.id) {
                context.delete(exercise)
            }
        }
    }

    /// Exercises used by a logged set, a workout's slot, or a plan row that belongs to no day (which restoring
    /// leaves alone). The rows of the plan's days don't count: after a restore they only use the picture's exercises.
    @MainActor
    private static func exerciseIDsUsedOutsideThePlan(in context: ModelContext) throws -> Set<UUID> {
        var ids = Set(try context.fetch(FetchDescriptor<WorkoutSet>()).compactMap { $0.exercise?.id })
        ids.formUnion(try context.fetch(FetchDescriptor<WorkoutExercise>()).compactMap { $0.exercise?.id })
        ids.formUnion(try context.fetch(FetchDescriptor<PlanExercise>())
            .compactMap { $0.planDay == nil ? $0.exercise?.id : nil })
        return ids
    }

    // MARK: Comparing

    /// The picture without the workout links, which change by themselves as workouts are logged and deleted.
    var withoutWorkouts: PlanPicture {
        var picture = self
        for index in picture.days.indices { picture.days[index].workoutIDs = [] }
        return picture
    }

    /// Whether the plan is the same in both, ignoring what changes by itself: workouts being logged or
    /// deleted, and exercises a history import adds or takes away.
    func hasSamePlan(as other: PlanPicture) -> Bool {
        let otherExercises = Dictionary(other.exercises.map { ($0.id, $0) }) { first, _ in first }
        return withoutWorkouts.days == other.withoutWorkouts.days
            && exercises.allSatisfy { otherExercises[$0.id] == nil || otherExercises[$0.id] == $0 }
    }
}

// MARK: Copying between values and models

@MainActor
private extension PlanPicture.Row {
    init(_ row: PlanExercise) {
        self.init(
            id: row.id, exerciseID: row.exercise?.id, sortOrder: row.sortOrder, targetSets: row.targetSets,
            repRangeLow: row.repRangeLow, repRangeHigh: row.repRangeHigh, restSeconds: row.restSeconds,
            notes: row.notes, supersetGroup: row.supersetGroup)
    }

    func write(to row: PlanExercise, exercise: Exercise?) {
        row.exercise = exercise
        row.sortOrder = sortOrder
        row.targetSets = targetSets
        row.repRangeLow = repRangeLow
        row.repRangeHigh = repRangeHigh
        row.restSeconds = restSeconds
        row.notes = notes
        row.supersetGroup = supersetGroup
    }

    func insertNew(in context: ModelContext) -> PlanExercise {
        let row = PlanExercise(
            exercise: nil, sortOrder: sortOrder, targetSets: targetSets, repRangeLow: repRangeLow,
            repRangeHigh: repRangeHigh, restSeconds: restSeconds, notes: notes, supersetGroup: supersetGroup)
        row.id = id
        context.insert(row)
        return row
    }
}

@MainActor
private extension PlanPicture.Day {
    func write(to day: PlanDay, exercises: [UUID: Exercise], in context: ModelContext) {
        // Read before the day is changed: if the day's rows were not loaded yet when its first property is
        // written, SwiftData stops the app in `rollback()` after a failed save (seen on macOS 27 with a read-only store).
        let storedRows = day.exercises

        day.name = name
        day.sortOrder = sortOrder
        day.notes = notes

        let rowsByID = Dictionary(storedRows.map { ($0.id, $0) }) { first, _ in first }
        for item in rows {
            let row = rowsByID[item.id] ?? item.insertNew(in: context)
            item.write(to: row, exercise: item.exerciseID.flatMap { exercises[$0] })
            if row.planDay?.id != id { row.planDay = day }
        }
        let keptIDs = Set(rows.map(\.id))
        for row in storedRows where !keptIDs.contains(row.id) {
            context.delete(row)
        }
    }

    func insertNew(in context: ModelContext) -> PlanDay {
        let day = PlanDay(name: name, sortOrder: sortOrder, notes: notes)
        day.id = id
        context.insert(day)
        return day
    }
}

@MainActor
private extension PlanPicture.LibraryExercise {
    init(_ exercise: Exercise) {
        self.init(
            id: exercise.id, name: exercise.name, primaryMuscles: exercise.primaryMuscles,
            equipment: exercise.equipment, formCues: exercise.formCues, isUnilateral: exercise.isUnilateral,
            defaultRestSeconds: exercise.defaultRestSeconds)
    }

    func write(to exercise: Exercise) {
        exercise.name = name
        exercise.primaryMuscles = primaryMuscles
        exercise.equipment = equipment
        exercise.formCues = formCues
        exercise.isUnilateral = isUnilateral
        exercise.defaultRestSeconds = defaultRestSeconds
    }

    func insertNew(in context: ModelContext) -> Exercise {
        let exercise = Exercise(
            name: name, primaryMuscles: primaryMuscles, equipment: equipment, formCues: formCues,
            isUnilateral: isUnilateral, defaultRestSeconds: defaultRestSeconds)
        exercise.id = id
        context.insert(exercise)
        return exercise
    }
}
