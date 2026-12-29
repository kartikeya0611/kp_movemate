import Foundation
import Testing
@testable import WorkoutCore

struct MuscleTargetsTests {
    private func library() throws -> MuscleTargets {
        try MuscleTargets(data: exerciseMusclesData())
    }

    @Test func everyPlanAndGuideExerciseIsInTheList() throws {
        struct Guides: Decodable {
            let guides: [ExerciseGuide]
        }
        let planNames = try PlanFile.decode(from: seedPlanData()).exercises.map(\.name)
        let guideNames = try JSONDecoder().decode(Guides.self, from: exerciseGuidesData()).guides.map(\.exercise)
        let listed = try library().entries.map(\.exercise)

        #expect(Set(listed) == Set(planNames).union(guideNames))
        #expect(listed.count == 37)
        #expect(Set(listed.map(NameKey.key)).count == listed.count, "A name is listed twice")
    }

    /// Parts and basis outside the known ones already fail to decode.
    @Test func everyEntryIsComplete() throws {
        let entries = try library().entries
        try #require(entries.isEmpty == false)

        for entry in entries {
            #expect(!NameKey.trimmed(entry.words).isEmpty, "\(entry.exercise) has no words")
            #expect(Set(entry.parts).count == entry.parts.count, "\(entry.exercise) repeats a part")
            let hasSource = !NameKey.trimmed(entry.source).isEmpty
            #expect(hasSource == (entry.basis == .studied), "\(entry.exercise): only studied entries have a source")
        }
    }

    @Test func onlyTheWalkLightsNothing() throws {
        let unlit = try library().entries.filter(\.parts.isEmpty).map(\.exercise)

        #expect(unlit == ["Treadmill Incline Walk"])
    }

    @Test(arguments: [
        ("Dumbbell Incline Bench Press", [BodyPart.upperChest], "Upper chest"),
        ("Leg Press", [.outerQuad, .innerQuad, .mainGlutes, .upperGlutes], "Outer + inner quads, glutes"),
        ("Cable Rope Triceps Pushdown", [.tricepsLong, .tricepsRest], "Whole triceps"),
        ("Machine Seated Calf Raise", [.lowerCalf], "Lower calf"),
    ])
    func approvedTargets(name: String, parts: [BodyPart], words: String) throws {
        let target = try library().target(exercise: name, muscles: [])

        #expect(target == MuscleTarget(parts: Set(parts), words: words))
    }

    @Test func listWinsOverStoredMuscles() throws {
        let target = try library().target(exercise: " LEG press ", muscles: ["biceps"])

        #expect(target.parts == [.outerQuad, .innerQuad, .mainGlutes, .upperGlutes])
    }

    @Test func unlistedExerciseUsesStoredMuscles() throws {
        let target = try library().target(exercise: "Sled Push", muscles: ["quads"])

        #expect(target == MuscleTarget(parts: [.outerQuad, .innerQuad, .middleQuad], words: "Quads"))
    }

    @MainActor
    @Test func targetOfAStoredExercise() throws {
        let context = try makeContext()
        let exercise = makeExercise("Lying Leg Curl", muscles: ["biceps"], in: context)

        #expect(try library().target(for: exercise).parts == [.hamstrings])
    }

    @MainActor
    @Test func noExerciseLightsNothing() throws {
        #expect(try library().target(for: nil) == MuscleTarget(parts: [], words: nil))
    }

    @Test func emptyListStillReadsStoredMuscles() {
        let target = MuscleTargets.empty.target(exercise: "Leg Press", muscles: ["lats"])

        #expect(target.parts == [.lats])
    }

    @Test func unknownPartMakesTheFileUnreadable() {
        let json = """
        {"version": 1, "exercises": [
            {"exercise": "Dip", "parts": ["wings"], "words": "Wings", "basis": "usual", "source": ""}
        ]}
        """

        #expect(throws: DecodingError.self) {
            try MuscleTargets(data: Data(json.utf8))
        }
    }
}
