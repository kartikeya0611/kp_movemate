import Foundation

// The rows of a backup: one per stored model, with the model's stored properties under the same names and
// types. A link is the id of the row it points to, written on the side that owns it. `CodingKeys` lists the
// keys written to the file; renaming one would stop old backups being read.

/// Everything a backup holds, as flat lists linked by id, so nothing depends on nesting.
public struct BackupData: Codable, Equatable, Sendable {
    var exercises: [ExerciseRow]
    var planDays: [PlanDayRow]
    var planExercises: [PlanExerciseRow]
    var workouts: [WorkoutRow]
    var workoutExercises: [WorkoutExerciseRow]
    var workoutSets: [WorkoutSetRow]
    var bodyMetrics: [BodyMetricRow]

    var counts: BackupCounts {
        BackupCounts(workouts: workouts.count, planDays: planDays.count, bodyMetrics: bodyMetrics.count)
    }

    /// Every list by id, so the same data is always written as the same bytes.
    func sorted() -> BackupData {
        BackupData(
            exercises: exercises.sorted { $0.id < $1.id },
            planDays: planDays.sorted { $0.id < $1.id },
            planExercises: planExercises.sorted { $0.id < $1.id },
            workouts: workouts.sorted { $0.id < $1.id },
            workoutExercises: workoutExercises.sorted { $0.id < $1.id },
            workoutSets: workoutSets.sorted { $0.id < $1.id },
            bodyMetrics: bodyMetrics.sorted { $0.id < $1.id })
    }

    /// Ids are unique within their list, and every link points to a row that is here.
    var linksAreSound: Bool {
        func ids(_ all: [UUID]) -> Set<UUID>? {
            let unique = Set(all)
            return unique.count == all.count ? unique : nil
        }
        guard let exerciseIDs = ids(exercises.map(\.id)),
              let dayIDs = ids(planDays.map(\.id)),
              ids(planExercises.map(\.id)) != nil,
              let workoutIDs = ids(workouts.map(\.id)),
              let slotIDs = ids(workoutExercises.map(\.id)),
              ids(workoutSets.map(\.id)) != nil,
              ids(bodyMetrics.map(\.id)) != nil
        else { return false }

        func found(_ link: UUID?, in ids: Set<UUID>) -> Bool {
            link.map(ids.contains) ?? true
        }
        return planExercises.allSatisfy { found($0.planDay, in: dayIDs) && found($0.exercise, in: exerciseIDs) }
            && workouts.allSatisfy { found($0.planDay, in: dayIDs) }
            && workoutExercises.allSatisfy {
                found($0.workout, in: workoutIDs) && found($0.exercise, in: exerciseIDs)
            }
            && workoutSets.allSatisfy {
                found($0.workout, in: workoutIDs) && found($0.workoutExercise, in: slotIDs)
                    && found($0.exercise, in: exerciseIDs)
            }
    }
}

/// How much a backup holds, for the header and the restore screen.
public struct BackupCounts: Codable, Equatable, Sendable {
    public var workouts, planDays, bodyMetrics: Int

    public init(workouts: Int, planDays: Int, bodyMetrics: Int) {
        self.workouts = workouts
        self.planDays = planDays
        self.bodyMetrics = bodyMetrics
    }
}

/// An `Exercise`.
struct ExerciseRow: Codable, Equatable, Sendable {
    var id: UUID
    var name: String
    var primaryMuscles: [String]
    var equipment: String
    var demoVideoName: String?
    var formCues: [String]
    var isUnilateral: Bool
    var defaultRestSeconds: Int

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, name, primaryMuscles, equipment, demoVideoName, formCues, isUnilateral, defaultRestSeconds
    }
}

/// A `PlanDay`.
struct PlanDayRow: Codable, Equatable, Sendable {
    var id: UUID
    var name: String
    var sortOrder: Int
    var notes: String?

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, name, sortOrder, notes
    }
}

/// A `PlanExercise`.
struct PlanExerciseRow: Codable, Equatable, Sendable {
    var id: UUID
    var planDay: UUID?
    var exercise: UUID?
    var sortOrder: Int
    var targetSets: Int
    var repRangeLow: Int?
    var repRangeHigh: Int?
    var restSeconds: Int
    var notes: String
    var supersetGroup: Int?

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, planDay, exercise, sortOrder, targetSets, repRangeLow, repRangeHigh, restSeconds, notes,
             supersetGroup
    }
}

/// A `Workout`.
struct WorkoutRow: Codable, Equatable, Sendable {
    var id: UUID
    var planDay: UUID?
    var title: String
    var startedAt: Date
    var finishedAt: Date?
    var durationMinutes: Int?
    var source: WorkoutSource
    var notes: String?

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, planDay, title, startedAt, finishedAt, durationMinutes, source, notes
    }
}

/// A `WorkoutExercise`.
struct WorkoutExerciseRow: Codable, Equatable, Sendable {
    var id: UUID
    var workout: UUID?
    var exercise: UUID?
    var sortOrder: Int
    var targetSets: Int
    var repRangeLow: Int?
    var repRangeHigh: Int?
    var restSeconds: Int
    var notes: String
    var supersetGroup: Int?

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, workout, exercise, sortOrder, targetSets, repRangeLow, repRangeHigh, restSeconds, notes,
             supersetGroup
    }
}

/// A `WorkoutSet`.
struct WorkoutSetRow: Codable, Equatable, Sendable {
    var id: UUID
    var workout: UUID?
    var workoutExercise: UUID?
    var rowOrder: Int
    var exercise: UUID?
    var setIndex: Int
    var setType: SetType
    var weightKg: Double?
    var reps: Int?
    var side: Side?
    var durationMinutes: Double?
    var speedKmh: Double?
    var inclinePercent: Double?
    var completedAt: Date?
    var targetRestSeconds: Int?
    var actualRestSeconds: Int?

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, workout, workoutExercise, rowOrder, exercise, setIndex, setType, weightKg, reps, side,
             durationMinutes, speedKmh, inclinePercent, completedAt, targetRestSeconds, actualRestSeconds
    }
}

/// A `BodyMetric`.
struct BodyMetricRow: Codable, Equatable, Sendable {
    var id: UUID
    var measuredAt: Date
    var weightKg: Double
    var waistCm: Double?

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, measuredAt, weightKg, waistCm
    }
}
