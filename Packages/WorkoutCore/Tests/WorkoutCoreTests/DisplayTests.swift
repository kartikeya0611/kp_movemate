import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct DisplayTests {
    /// Seeds the real plan and returns the day with the given name.
    private func day(_ name: String, in ctx: ModelContext) throws -> PlanDay {
        try PlanImporter.seedIfEmpty(context: ctx, planData: seedPlanData())
        let days = try ctx.fetch(FetchDescriptor<PlanDay>())
        return try #require(days.first { $0.name == name })
    }

    @Test(arguments: [("Pull", 65), ("Push", 60), ("Legs", 70), ("Upper", 70), ("Delts + Arms", 65)])
    func estimatedMinutes(dayName: String, minutes: Int) throws {
        let ctx = try makeContext()
        #expect(PlanSummary.estimatedMinutes(for: try day(dayName, in: ctx)) == minutes)
    }

    @Test func setCountLeavesOutCardio() throws {
        let ctx = try makeContext()
        let pull = try day("Pull", in: ctx)
        let strength = pull.exercises.filter { $0.exercise?.kind != .cardio }

        #expect(strength.count == pull.exercises.count - 1)
        #expect(PlanSummary.setCount(for: pull) == 20)
    }

    @Test func estimatedMinutesLeavesOutDeletedRows() throws {
        let ctx = try makeContext()
        let pull = try day("Pull", in: ctx)
        try ctx.save()
        // 3 sets with 2:30 rest, about 10 of the 65 minutes.
        ctx.delete(pull.sortedExercises[0])

        #expect(PlanSummary.estimatedMinutes(for: pull) == 55)
        try ctx.save()
        #expect(PlanSummary.estimatedMinutes(for: pull) == 55)
    }

    @Test func setsLines() throws {
        let ctx = try makeContext()
        let pull = try day("Pull", in: ctx)
        #expect(PlanSummary.setsLine(for: pull.sortedExercises[0]) == "3 sets × 8–12 · rest 2:30")
        #expect(PlanSummary.setsLine(for: try #require(pull.sortedExercises.last)) == "15 minutes at 5.5 km/h, 10% incline")

        let fixed = PlanExercise(exercise: pull.sortedExercises[0].exercise, sortOrder: 0, targetSets: 2,
                                 repRangeLow: 12, repRangeHigh: 12, restSeconds: 60, notes: "")
        #expect(PlanSummary.setsLine(for: fixed) == "2 sets × 12 · rest 1:00")
    }

    @Test func setsLinesOfAWorkout() throws {
        let ctx = try makeContext()
        let pull = try day("Pull", in: ctx)
        let items = try WorkoutSession.start(day: pull, at: .now, in: ctx).sortedExercises
        #expect(PlanSummary.setsLine(for: items[0]) == "3 sets × 8–12 · rest 2:30")
        #expect(PlanSummary.setsLine(for: try #require(items.last)) == nil, "cardio has no sets, and its note is shown")

        // Added during the workout: no target reps.
        items[0].repRangeLow = nil
        items[0].repRangeHigh = nil
        #expect(PlanSummary.setsLine(for: items[0]) == "3 sets · rest 2:30")
        // Imported history knows no target at all.
        items[0].targetSets = 0
        #expect(PlanSummary.setsLine(for: items[0]) == nil)
    }

    @Test func formatRest() {
        #expect(PlanSummary.formatRest(seconds: 90) == "1:30")
        #expect(PlanSummary.formatRest(seconds: 0) == "0:00")
    }

    @Test func displayNotesBlankIsNil() {
        #expect(PlanSummary.displayNotes(nil) == nil)
        #expect(PlanSummary.displayNotes("  ") == nil)
        #expect(PlanSummary.displayNotes("Per side") == "Per side")
    }

    @Test(arguments: [("Preacher Curl (EZ Bar)", "preacher-curl-ez-bar"), ("Pull-Up", "pull-up"),
                      ("Machine Hip Abduction (Seated)", "machine-hip-abduction-seated"), ("Delts + Arms", "delts-arms")])
    func slug(name: String, expected: String) {
        #expect(ExerciseSlug.slug(name) == expected)
    }

    @Test func fallbackSymbolCoversAllEquipment() {
        for equipment in ["bodyweight", "cable", "dumbbell", "ez bar", "machine", "smith machine", "treadmill", "unknown-thing"] {
            #expect(!EquipmentSymbol.name(for: equipment).isEmpty)
        }
        #expect(EquipmentSymbol.name(for: "treadmill") == "figure.walk")
        #expect(EquipmentSymbol.name(for: "unknown-thing") == "dumbbell.fill")
    }
}
