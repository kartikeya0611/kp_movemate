import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

/// Fails when a model gets a property or relationship that the backup doesn't know about.
struct BackupCompletenessTests {
    /// Each model's list in `BackupData` and the keys of its row.
    private let rows: [String: (list: String, keys: [String])] = [
        "Exercise": ("exercises", ExerciseRow.CodingKeys.allCases.map(\.rawValue)),
        "PlanDay": ("planDays", PlanDayRow.CodingKeys.allCases.map(\.rawValue)),
        "PlanExercise": ("planExercises", PlanExerciseRow.CodingKeys.allCases.map(\.rawValue)),
        "Workout": ("workouts", WorkoutRow.CodingKeys.allCases.map(\.rawValue)),
        "WorkoutExercise": ("workoutExercises", WorkoutExerciseRow.CodingKeys.allCases.map(\.rawValue)),
        "WorkoutSet": ("workoutSets", WorkoutSetRow.CodingKeys.allCases.map(\.rawValue)),
        "BodyMetric": ("bodyMetrics", BodyMetricRow.CodingKeys.allCases.map(\.rawValue)),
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
        #expect(Set(entities.map(\.name)) == Set(rows.keys), """
            The models and the backup's rows differ. Give a new model a row in BackupData.swift, add it to \
            BackupReader, BackupRestorer and the `insert` in BackupReaderTests, and raise BackupFile.version.
            """)
        for entity in entities {
            let stored = Set(entity.storedProperties.map(\.name))
            let notInRows = listSide[entity.name] ?? []
            #expect(notInRows.isSubset(of: stored))
            #expect(stored.subtracting(notInRows) == Set(rows[entity.name]?.keys ?? []), """
                \(entity.name) and its backup row differ. Add the property or link to the row in \
                BackupData.swift, to BackupReader, BackupRestorer, the `insert` in BackupReaderTests and \
                makeBackupData(), and raise BackupFile.version.
                """)
        }
    }

    /// An optional property of a row may be left out wherever the row is made, so the compiler doesn't notice a
    /// reader or restorer that drops it. The round trip tests only notice if the made-up data gives it a value.
    @Test func everyKeyHasAValueInTheMadeUpData() throws {
        let encoded = try JSONEncoder().encode(makeFinishedBackupData())
        let lists = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: [[String: Any]]])

        for (model, row) in rows {
            // A nil optional is left out of the JSON.
            let withValue = Set((lists[row.list] ?? []).flatMap { values in
                values.filter { !($0.value is NSNull) }.keys
            })
            #expect(withValue == Set(row.keys), """
                \(model): a key has no value in any row of makeBackupData(). Give it one there, and add it to \
                BackupReader, BackupRestorer and the `insert` in BackupReaderTests.
                """)
        }
    }
}
