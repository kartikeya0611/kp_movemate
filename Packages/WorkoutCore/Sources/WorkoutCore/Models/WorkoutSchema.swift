import Foundation
import SwiftData

/// Version 2: adds `WorkoutExercise` and links sets to it (slice 2, logging). Uses the live classes.
public enum WorkoutSchemaV2: VersionedSchema {
    public static let versionIdentifier = Schema.Version(2, 0, 0)
    public static var models: [any PersistentModel.Type] {
        [Exercise.self, PlanDay.self, PlanExercise.self, Workout.self, WorkoutExercise.self,
         WorkoutSet.self, BodyMetric.self]
    }
}

/// How SwiftData upgrades an older store on the phone to the current version.
public enum WorkoutMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] { [WorkoutSchemaV1.self, WorkoutSchemaV2.self] }
    /// V2 only adds an entity and optional fields, so SwiftData can migrate it on its own.
    public static var stages: [MigrationStage] { [migrateV1toV2] }

    static let migrateV1toV2 = MigrationStage.lightweight(
        fromVersion: WorkoutSchemaV1.self, toVersion: WorkoutSchemaV2.self
    )
}

/// The current model list.
public enum WorkoutSchema {
    public static var models: [any PersistentModel.Type] { WorkoutSchemaV2.models }
}

/// Creates the app's data store, upgrading an older one on disk if needed.
public enum WorkoutStore {
    /// - Parameters:
    ///   - inMemory: keep everything in memory (previews, UI tests, unit tests).
    ///   - url: a specific store file (tests); nil means the app's default location.
    public static func makeContainer(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let schema = Schema(versionedSchema: WorkoutSchemaV2.self)
        let configuration = if let url {
            ModelConfiguration(schema: schema, url: url)
        } else {
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        }
        return try ModelContainer(
            for: schema, migrationPlan: WorkoutMigrationPlan.self, configurations: configuration
        )
    }
}
