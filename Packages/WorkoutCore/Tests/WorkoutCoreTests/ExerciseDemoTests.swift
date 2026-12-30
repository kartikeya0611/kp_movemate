import Foundation
import SwiftData
import Testing
@testable import WorkoutCore

@MainActor
struct ExerciseDemoTests {
    private func exercise(
        _ name: String = "Lat Pulldown",
        muscles: [String] = ["lats"],
        formCues: [String] = ["Old cue"],
        isUnilateral: Bool = false
    ) -> Exercise {
        Exercise(
            name: name, primaryMuscles: muscles, equipment: "cable",
            formCues: formCues, isUnilateral: isUnilateral, defaultRestSeconds: 90
        )
    }

    /// A library holding one guide for "Lat Pulldown". `videoID` is written into the JSON as it is.
    private func library(videoID: String = "EUIri47Epcg") throws -> ExerciseGuideLibrary {
        let json = """
        {"version": 1, "guides": [
            {"exercise": "Lat Pulldown", "youtubeVideoID": "\(videoID)",
             "do": [" Elbows down ", ""], "avoid": ["  ", "Swinging\\n"]}
        ]}
        """
        return try ExerciseGuideLibrary(data: Data(json.utf8))
    }

    @Test func guideTipsReplaceFormCues() throws {
        let subject = exercise()
        let demo = ExerciseDemo(exercise: subject, library: try library())

        #expect(demo.exerciseID == subject.id)

        #expect(demo.name == "Lat Pulldown")
        #expect(demo.id == "Lat Pulldown")
        #expect(demo.equipment == "cable")
        #expect(demo.muscles == ["lats"])
        #expect(demo.doTips == ["Elbows down"])
        #expect(demo.avoidTips == ["Swinging"])
        #expect(demo.videoID == "EUIri47Epcg")
    }

    @Test func withoutAGuideFormCuesAreTheDoTips() {
        let demo = ExerciseDemo(exercise: exercise(formCues: ["Chest up", "Slow down"]), library: .empty)

        #expect(demo.doTips == ["Chest up", "Slow down"])
        #expect(demo.avoidTips == [])
        #expect(demo.videoID == nil)
    }

    @Test func blankFormCuesAreDropped() {
        let demo = ExerciseDemo(exercise: exercise(formCues: ["", "  ", " Chest up "]), library: .empty)

        #expect(demo.doTips == ["Chest up"])
    }

    @Test(arguments: [#"\"><script>"#, "EUIri47Epc", "EUIri47Epcg1", "EUIri47Ep g", "EUIri47Epcé"])
    func badVideoIDIsDropped(videoID: String) throws {
        let demo = ExerciseDemo(exercise: exercise(), library: try library(videoID: videoID))

        #expect(demo.videoID == nil)
        #expect(demo.doTips == ["Elbows down"])
    }

    @Test(arguments: [
        (true, ["lats"], true),
        (false, ["lats"], false),
        (true, ["cardio"], false)
    ])
    func perSideIsForStrengthOnly(isUnilateral: Bool, muscles: [String], expected: Bool) {
        let subject = exercise(muscles: muscles, isUnilateral: isUnilateral)

        #expect(ExerciseDemo(exercise: subject, library: .empty).isPerSide == expected)
    }

    @Test func demoOutlivesItsExercise() throws {
        let ctx = try makeContext()
        let subject = exercise()
        ctx.insert(subject)
        try ctx.save()
        let demo = ExerciseDemo(exercise: subject, library: try library())
        let copy = demo

        ctx.delete(subject)
        try ctx.save()

        #expect(demo == copy)
        #expect(demo.name == "Lat Pulldown")
        #expect(demo.muscles == ["lats"])
    }

    @Test(arguments: [
        ("Lat Pulldown", "https://www.youtube.com/results?search_query=Lat%20Pulldown"),
        ("Curl + Press & Hold", "https://www.youtube.com/results?search_query=Curl%20%2B%20Press%20%26%20Hold"),
        ("Développé", "https://www.youtube.com/results?search_query=D%C3%A9velopp%C3%A9")
    ])
    func searchLink(name: String, expected: String) {
        let demo = ExerciseDemo(exercise: exercise(name), library: .empty)

        #expect(demo.searchURL.absoluteString == expected)
    }
}
