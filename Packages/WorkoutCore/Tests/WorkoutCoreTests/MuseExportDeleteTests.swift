import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

/// Deleting while the exporter reads. SwiftData stops the whole process when a deleted model is
/// followed, so these tests pass by the test run surviving.
@MainActor
struct MuseExportDeleteTests {
    /// Made-up workouts, each on its own plan day when there are days.
    private func fill(_ ctx: ModelContext, workouts: Int, days: Int) throws {
        let exercises = ["Cable Row", "Face Pull"].map { makeExercise($0, in: ctx) }
        let planDays = (0..<days).map { number in
            let day = PlanDay(name: "Day \(number)", sortOrder: number, notes: nil)
            ctx.insert(day)
            for (order, exercise) in exercises.enumerated() {
                let planned = PlanExercise(
                    exercise: exercise, sortOrder: order, targetSets: 3, repRangeLow: 8, repRangeHigh: 10,
                    restSeconds: 90, notes: "")
                ctx.insert(planned)
                planned.planDay = day
            }
            return day
        }
        for number in 0..<workouts {
            let workout = logWorkout(
                ctx, exercise: exercises[number % 2],
                startedAt: Date(timeIntervalSince1970: 1_700_000_000 + Double(number) * 86_400),
                sets: (0..<8).map { ($0, nil, .normal, 40, 10) })
            if !planDays.isEmpty { workout.planDay = planDays[number % planDays.count] }
        }
        try ctx.save()
    }

    /// Runs `read` over and over while `delete` removes one item at a time on the main actor.
    private func readWhileDeleting<Item>(
        workouts: Int, days: Int,
        items: (ModelContext) throws -> [Item],
        delete: (Item, ModelContext) throws -> Void,
        read: @escaping @Sendable (MuseExporter, [String]) async throws -> Void
    ) async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let container = try WorkoutStore.makeContainer(url: folder.appending(path: "test.store"))
        let ctx = ModelContext(container)
        ctx.autosaveEnabled = false
        try fill(ctx, workouts: workouts, days: days)
        let ids = try ctx.fetch(FetchDescriptor<Workout>()).map(\.id.uuidString)
        let exporter = MuseExporter(modelContainer: container)

        let reading = Task.detached {
            while !Task.isCancelled {
                do { try await read(exporter, ids) } catch is CancellationError {}
            }
        }
        for item in try items(ctx) {
            try delete(item, ctx)
            try ctx.save()
            try await Task.sleep(for: .milliseconds(2))
        }
        reading.cancel()
        try await reading.value
    }

    private func allWorkouts(_ ctx: ModelContext) throws -> [Workout] {
        try ctx.fetch(FetchDescriptor<Workout>())
    }

    private func allDays(_ ctx: ModelContext) throws -> [PlanDay] {
        try ctx.fetch(FetchDescriptor<PlanDay>())
    }

    /// The way the app removes a day: workouts lose their link first.
    private func removeDay(_ day: PlanDay, _ ctx: ModelContext) throws {
        PlanEditor.removeDay(day, workouts: try allWorkouts(ctx), in: ctx)
    }

    @Test func deletingWorkoutsDuringAChecklist() async throws {
        try await readWhileDeleting(
            workouts: 200, days: 0, items: allWorkouts, delete: { $1.delete($0) },
            read: { exporter, _ in _ = try await exporter.checklist() })
    }

    @Test func deletingWorkoutsWhileTheyAreRead() async throws {
        try await readWhileDeleting(
            workouts: 200, days: 0, items: allWorkouts, delete: { $1.delete($0) },
            read: { exporter, ids in _ = try await exporter.workouts(ids: ids) })
    }

    @Test func deletingPlanDaysDuringAChecklist() async throws {
        try await readWhileDeleting(
            workouts: 200, days: 100, items: allDays, delete: removeDay,
            read: { exporter, _ in _ = try await exporter.checklist() })
    }

    @Test func deletingPlanDaysWhileThePlanIsRead() async throws {
        try await readWhileDeleting(
            workouts: 0, days: 150, items: allDays, delete: removeDay,
            read: { exporter, _ in _ = try await exporter.document(.plan) })
    }
}
