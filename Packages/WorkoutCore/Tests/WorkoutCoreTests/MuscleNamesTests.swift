import Testing
@testable import WorkoutCore

struct MuscleNamesTests {
    @Test func all20SeedNamesAreKnown() throws {
        let exercises = try PlanFile.decode(from: seedPlanData()).exercises
        let names = Set(exercises.flatMap(\.primaryMuscles)).subtracting(["cardio"])

        #expect(names.count == 20)
        for name in names {
            #expect(!MuscleNames.target(for: [name]).parts.isEmpty, "\(name) is unknown")
        }
    }

    @Test func oddSpellingsAndUnknownNames() {
        let target = MuscleNames.target(for: [" Lats ", "GLUTES", "rhomboid stuff"])

        #expect(target == MuscleTarget(parts: [.lats, .mainGlutes, .upperGlutes], words: "Lats, glutes"))
    }

    @Test(arguments: [["neck"], ["lower traps"], ["cardio"], []])
    func unknownOnlyLightsNothing(names: [String]) {
        #expect(MuscleNames.target(for: names) == MuscleTarget(parts: [], words: nil))
    }

    @Test func neverGuessesFromTheName() {
        let target = MuscleTargets.empty.target(exercise: "Biceps Blaster", muscles: [])

        #expect(target.parts.isEmpty)
    }

    @Test(arguments: [
        ("pectorals", [BodyPart.upperChest, .lowerChest], "Chest"),
        ("lower chest", [.lowerChest], "Lower chest"),
        ("anterior deltoid", [.frontShoulder], "Front shoulder"),
        ("medial delts", [.sideShoulder], "Side shoulder"),
        ("posterior shoulders", [.rearShoulder], "Rear shoulder"),
        ("shoulders", [.frontShoulder, .sideShoulder, .rearShoulder], "Shoulders"),
        ("brachioradialis", [.upperForearm], "Upper forearm"),
        ("forearm", [.upperForearm], "Forearms"),
        ("back", [.lats, .upperBack], "Back"),
        ("mid traps", [.upperBack], "Upper back"),
        ("traps", [.upperTraps], "Upper traps"),
        ("erector spinae", [.lowerBack], "Lower back"),
        ("core", [.upperAbs, .lowerAbs], "Abs"),
        ("obliques", [.sideAbs], "Side abs"),
        ("glute medius", [.sideGlutes], "Side glutes"),
        ("hip adductors", [.innerThighs], "Inner thighs"),
        ("calf", [.upperCalf, .lowerCalf], "Calves"),
        ("soleus", [.lowerCalf], "Lower calf"),
    ])
    func otherWords(name: String, parts: [BodyPart], words: String) {
        #expect(MuscleNames.target(for: [name]) == MuscleTarget(parts: Set(parts), words: words))
    }

    @Test(arguments: ["delt", "Deltoid", "shoulder"])
    func singularShoulderWordsMeanAllThreeParts(name: String) {
        let target = MuscleNames.target(for: [name])

        #expect(target == MuscleTarget(parts: [.frontShoulder, .sideShoulder, .rearShoulder], words: "Shoulders"))
    }

    @Test func repeatedMuscleIsSaidOnce() {
        #expect(MuscleNames.target(for: ["biceps", "Bicep"]).words == "Biceps")
    }

    @Test func everyPartBelongsToOneMuscle() {
        let parts = Muscle.allCases.flatMap(\.parts)

        #expect(parts.count == BodyPart.allCases.count)
        #expect(Set(parts) == Set(BodyPart.allCases))
        for muscle in Muscle.allCases {
            #expect(muscle.parts.allSatisfy { $0.muscle == muscle })
        }
    }

    @Test func sidesShownOnSmallDrawings() {
        let back = Set(BodyPart.allCases.filter { $0.mainSide == .back })

        #expect(back == [
            .rearShoulder, .tricepsLong, .tricepsRest, .lats, .upperBack, .upperTraps, .lowerBack,
            .hamstrings, .mainGlutes, .upperGlutes, .sideGlutes, .upperCalf, .lowerCalf,
        ])
    }
}
