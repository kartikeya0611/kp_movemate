import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

/// Fails when a model gets a property or relationship that the backup doesn't know about.
struct BackupCompletenessTests {
    /// The keys of each model's row.
    private let rowKeys: [String: [String]] = [
        "Exercise": ExerciseRow.CodingKeys.allCases.map(\.rawValue),
        "PlanDay": PlanDayRow.CodingKeys.allCases.map(\.rawValue),
        "PlanExercise": PlanExerciseRow.CodingKeys.allCases.map(\.rawValue),
        "Workout": WorkoutRow.CodingKeys.allCases.map(\.rawValue),
        "WorkoutExercise": WorkoutExerciseRow.CodingKeys.allCases.map(\.rawValue),
        "WorkoutSet": WorkoutSetRow.CodingKeys.allCases.map(\.rawValue),
        "BodyMetric": BodyMetricRow.CodingKeys.allCases.map(\.rawValue),
    ]

    /// Relationships no row holds, because the rows on their other side name the link.
    private let listSide: [String: Set<String>] = [
        "PlanDay": ["exercises"],
        "Workout": ["sets", "exercises"],
        "WorkoutExercise": ["sets"],
    ]

    @Test func completeness() {
        let entities = Schema(versionedSchema: WorkoutSchemaV2.self).entities

        #expect(entities.count == 7)
        #expect(Set(entities.map(\.name)) == Set(rowKeys.keys), """
            The models and the backup's rows differ. Give a new model a row in BackupData.swift, add it to \
            BackupReader and BackupRestorer, and raise BackupFile.version.
            """)
        for entity in entities {
            let stored = Set(entity.storedProperties.map(\.name))
            let notInRows = listSide[entity.name] ?? []
            #expect(notInRows.isSubset(of: stored))
            #expect(stored.subtracting(notInRows) == Set(rowKeys[entity.name] ?? []), """
                \(entity.name) and its backup row differ. Add the property or link to the row in \
                BackupData.swift, to BackupReader and BackupRestorer, and raise BackupFile.version.
                """)
        }
    }
}
