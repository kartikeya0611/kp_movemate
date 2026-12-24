import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct SnapshotBuilderTests {
    let ctx: ModelContext
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    init() throws {
        ctx = try makeContext()
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
    }

    @Test func copiesTheWorkout() throws {
        let workout = try startPull()
        let item = workout.sortedExercises[0]
        let set = item.sortedSets[0]
        set.weightKg = 70
        set.reps = 10
        set.completedAt = t0

        let info = SnapshotBuilder.info(for: workout)
        #expect(info.id == workout.id)
        #expect(info.title == "Pull")
        #expect(info.planDayID == workout.planDay?.id)
        #expect(info.startedAt == t0)
        #expect(info.exercises.map(\.id) == workout.sortedExercises.map(\.id))

        let slot = try #require(info.exercises.first)
        #expect(slot.exerciseID == item.exercise?.id)
        #expect(slot.name == "Lat Pulldown")
        #expect(slot.kind == .strength)
        #expect(slot.sortOrder == item.sortOrder)
        #expect(slot.targetSets == item.targetSets)
        #expect(slot.repRangeLow == item.repRangeLow)
        #expect(slot.repRangeHigh == item.repRangeHigh)
        #expect(slot.restSeconds == item.restSeconds)
        #expect(slot.notes == item.notes)
        #expect(slot.rows.map(\.id) == item.sortedSets.map(\.id))

        let row = try #require(slot.rows.first)
        #expect(row.setIndex == 0)
        #expect(row.rowOrder == 0)
        #expect(row.type == .normal)
        #expect(row.side == nil)
        #expect(row.values == SetValues(weightKg: 70, reps: 10))
        #expect(row.completedAt == t0)
        #expect(row.valuesChangedAt == nil)
        #expect(row.tickChangedAt == nil)
    }

    @Test func rowsCarryRestRules() throws {
        let workout = try startPull()
        let lat = workout.sortedExercises[0]
        try WorkoutSession.setType(.drop, for: lat.sortedSets[1], in: ctx)

        let slots = SnapshotBuilder.info(for: workout).exercises
        let single = try #require(slots.first { $0.name == "Single-Arm Cable Lat Pulldown" })
        #expect(single.rows[0].side == .left)
        #expect(single.rows[0].restAfterTick == nil)
        #expect(single.rows[1].side == .right)
        #expect(single.rows[1].restAfterTick == single.restSeconds)

        #expect(slots[0].rows[0].restAfterTick == slots[0].restSeconds)
        #expect(slots[0].rows[1].restAfterTick == nil) // drop set

        let walk = try #require(slots.first { $0.kind == .cardio })
        #expect(walk.rows.allSatisfy { $0.restAfterTick == nil })
    }

    @Test func numbersAndCounts() throws {
        let workout = try startPull()
        let lat = workout.sortedExercises[0]
        try WorkoutSession.setType(.drop, for: lat.sortedSets[1], in: ctx)

        let slots = SnapshotBuilder.info(for: workout).exercises
        let rows = slots[0].rows
        #expect(rows[0].number == 1)
        #expect(rows[2].number == 2)
        #expect(rows.allSatisfy { $0.setCount == 2 })

        // A left/right pair counts once.
        let single = try #require(slots.first { $0.name == "Single-Arm Cable Lat Pulldown" })
        #expect(single.rows.count == single.targetSets * 2)
        #expect(single.rows.allSatisfy { $0.setCount == single.targetSets })
        #expect(single.rows.prefix(4).map(\.number) == [1, 1, 2, 2])
    }

    @Test func wholePlanStaysSmall() throws {
        let days = try ctx.fetch(FetchDescriptor<PlanDay>())
        #expect(!days.isEmpty)
        for day in days {
            let workout = try WorkoutSession.start(day: day, at: t0, in: ctx)
            let info = SnapshotBuilder.info(for: workout)
            let snapshot = WorkoutSnapshot(
                revision: 1,
                workout: info,
                rest: RestTimer(setID: UUID(), startedAt: t0, seconds: 90, nextLabel: "Set 2 · Lat Pulldown"),
                appliedCommandIDs: (0..<200).map { _ in UUID() }
            )
            let data = try JSONEncoder().encode(snapshot)
            #expect(data.count < 50_000, "\(day.name)")
            #expect(try JSONDecoder().decode(WorkoutSnapshot.self, from: data) == snapshot)
            try WorkoutSession.discard(workout, in: ctx)
        }
    }

    private func startPull() throws -> Workout {
        let pull = try #require(try ctx.fetch(FetchDescriptor<PlanDay>()).first { $0.name == "Pull" })
        return try WorkoutSession.start(day: pull, at: t0, in: ctx)
    }
}
