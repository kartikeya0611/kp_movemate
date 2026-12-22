import Foundation
import SwiftData

/// Version 1 of the stored data. Later slices add V2, V3… and migration stages here.
public enum WorkoutSchemaV1: VersionedSchema {
    public static let versionIdentifier = Schema.Version(1, 0, 0)
    public static var models: [any PersistentModel.Type] {
        [Exercise.self, PlanDay.self, PlanExercise.self, Workout.self, WorkoutSet.self, BodyMetric.self]
    }
}

public enum WorkoutMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] { [WorkoutSchemaV1.self] }
    public static var stages: [MigrationStage] { [] }
}

/// The current model list, for creating a `ModelContainer`.
public enum WorkoutSchema {
    public static var models: [any PersistentModel.Type] { WorkoutSchemaV1.models }
}
