import Foundation
import Testing
@testable import WorkoutCore

struct ExerciseGuideTests {
    @Test func everyPlanExerciseHasACompleteGuide() throws {
        let library = try ExerciseGuideLibrary(data: exerciseGuidesData())
        let names = try PlanFile.decode(from: seedPlanData()).exercises.map(\.name)
        try #require(names.isEmpty == false)

        for name in names {
            let guide = try #require(library.guide(for: name), "\(name) has no guide")
            #expect(guide.doTips.count == 2 && guide.avoidTips.count == 2, "\(name) needs 2 do and 2 avoid tips")
            for tip in guide.doTips + guide.avoidTips {
                #expect(!tip.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(name) has a blank tip")
            }
            #expect(guide.youtubeVideoID?.wholeMatch(of: /[A-Za-z0-9_-]{11}/) != nil, "\(name) needs a video ID")
        }
    }

    @Test func lookupIgnoresCaseAndOuterSpaces() throws {
        let library = try ExerciseGuideLibrary(data: exerciseGuidesData())

        let guide = try #require(library.guide(for: " lat PULLDOWN "))

        #expect(guide.exercise == "Lat Pulldown")
    }

    @Test func unknownNameHasNoGuide() throws {
        let library = try ExerciseGuideLibrary(data: exerciseGuidesData())

        #expect(library.guide(for: "Sled Push") == nil)
    }

    @Test func firstGuideWinsForARepeatedName() throws {
        let json = """
        {"version": 1, "guides": [
            {"exercise": "Dip", "do": ["First"], "avoid": []},
            {"exercise": " DIP", "do": ["Second"], "avoid": []}
        ]}
        """

        let library = try ExerciseGuideLibrary(data: Data(json.utf8))

        #expect(library.guide(for: "Dip")?.doTips == ["First"])
    }

    @Test func emptyLibraryHasNoGuides() {
        #expect(ExerciseGuideLibrary.empty.guide(for: "Lat Pulldown") == nil)
    }

    @Test func brokenFileThrows() {
        #expect(throws: DecodingError.self) {
            try ExerciseGuideLibrary(data: Data("{".utf8))
        }
    }
}
