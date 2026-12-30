import Foundation
import Testing
@testable import WorkoutCore

struct MuscleTargetsTests {
    /// The approved table (design, "Which part each exercise lights"), typed out, not read from the list.
    static let approvedRows: [(String, [BodyPart])] = [
        ("Lat Pulldown", [.lats]),
        ("Single-Arm Cable Lat Pulldown", [.lats]),
        ("Pull-Up", [.lats]),
        ("Straight-Arm Pulldown", [.lats]),
        ("Chest-Supported Dumbbell Row", [.upperBack, .lats]),
        ("Cable Seated Row", [.upperBack, .lats]),
        ("Machine Reverse Fly", [.rearShoulder]),
        ("Cable Rope Face Pull", [.rearShoulder, .upperBack]),
        ("Dumbbell Shrugs", [.upperTraps]),
        ("Incline Dumbbell Curl", [.bicepsLong]),
        ("Preacher Curl (EZ Bar)", [.bicepsShort]),
        ("Dumbbell Concentration Curls", [.bicepsShort]),
        ("Cable Biceps Curl", [.bicepsLong, .bicepsShort]),
        ("Dumbbell Hammer Curl", [.bicepsLong, .bicepsShort, .upperForearm]),
        ("Dumbbell Incline Bench Press", [.upperChest]),
        ("Incline Press Machine", [.upperChest]),
        ("Low-to-High Cable Fly", [.upperChest]),
        ("Machine Chest Press", [.upperChest, .lowerChest]),
        ("Pec Deck Fly", [.upperChest, .lowerChest]),
        ("Machine Shoulder Press", [.frontShoulder, .sideShoulder]),
        ("Cable Lateral Raise", [.sideShoulder]),
        ("Machine Lateral Raise", [.sideShoulder]),
        ("Cable Overhead Triceps Extension", [.tricepsLong]),
        ("Cable Rope Triceps Pushdown", [.tricepsLong, .tricepsRest]),
        ("Machine Hack Squat", [.outerQuad, .innerQuad, .mainGlutes, .upperGlutes]),
        ("Leg Press", [.outerQuad, .innerQuad, .mainGlutes, .upperGlutes]),
        ("Seated Leg Extension", [.middleQuad]),
        ("Lying Leg Curl", [.hamstrings]),
        ("Smith Machine Hip Thrust", [.mainGlutes, .upperGlutes]),
        ("Machine Hip Abduction (Seated)", [.sideGlutes, .upperGlutes]),
        ("Machine Hip Adduction (Seated)", [.innerThighs]),
        ("Dumbbell Standing Calf Raise", [.upperCalf]),
        ("Machine Seated Calf Raise", [.lowerCalf]),
        ("High Cable Kneeling Crunch", [.upperAbs]),
        ("Hanging Leg Raises", [.lowerAbs]),
        ("Cable Wood Chop", [.sideAbs]),
        ("Treadmill Incline Walk", []),
    ]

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

    @Test func all37ExercisesArePinned() throws {
        let listed = try library().entries.map(\.exercise)

        #expect(Self.approvedRows.count == 37)
        #expect(Set(Self.approvedRows.map(\.0)) == Set(listed))
    }

    @Test(arguments: approvedRows)
    func lightsExactlyTheApprovedParts(name: String, parts: [BodyPart]) throws {
        let entry = try library().entries.first { $0.exercise == name }

        #expect(try #require(entry, "\(name) is not in the list").parts.count == parts.count)
        #expect(try library().target(exercise: name, muscles: []).parts == Set(parts))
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
    @Test func cardioExerciseLightsNothingAndSaysNothing() throws {
        let context = try makeContext()
        let exercise = makeExercise("Made-up Climb", muscles: ["Cardio", "Quads"], in: context)

        #expect(try library().target(for: exercise) == MuscleTarget(parts: [], words: nil))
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
