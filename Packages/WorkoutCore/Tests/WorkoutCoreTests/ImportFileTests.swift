import Foundation
import Testing
@testable import WorkoutCore

struct ImportFileTests {
    private let planText = #"{"version":1,"exercises":[],"planDays":[]}"#
    private let historyText = #"{"version":1,"workouts":[]}"#
    private let notMuse = "This doesn't look like a Muse file"

    /// Reads `text` and returns the error it throws, or fails the test if it reads fine.
    private func readError(_ text: String, sourceLocation: SourceLocation = #_sourceLocation) -> ImportError? {
        do {
            _ = try ImportFile.read(text: text)
            Issue.record("Expected an ImportError", sourceLocation: sourceLocation)
            return nil
        } catch {
            return error
        }
    }

    @Test func detectsPlan() throws {
        let result = try ImportFile.read(text: planText)
        guard case .plan = result.file else { Issue.record("Expected a plan"); return }
    }

    @Test func detectsHistory() throws {
        let result = try ImportFile.read(text: historyText)
        guard case .history = result.file else { Issue.record("Expected a history"); return }
    }

    @Test func readsADataFile() throws {
        let result = try ImportFile.read(data: Data(planText.utf8))
        guard case .plan = result.file else { Issue.record("Expected a plan"); return }
    }

    @Test func nonTextDataIsRejected() {
        #expect(throws: ImportError(field: nil, line: nil, reason: "The file isn't text")) {
            try ImportFile.read(data: Data([0xFF, 0xFE, 0x00, 0xC3, 0x28]))
        }
    }

    @Test func sourceRemembersTheJSONAndItsOffset() throws {
        let result = try ImportFile.read(text: "Here you go\n```json\n\(planText)\n```")
        #expect(result.source.json == planText)
        #expect(result.source.lineOffset == 2)
    }

    @Test func bothKeysRejected() {
        let error = readError(#"{"version":1,"planDays":[],"workouts":[]}"#)
        #expect(error?.field == nil)
        #expect(error?.line == nil)
        #expect(error?.reason != notMuse)
        #expect(error?.reason.contains("both") == true)
    }

    @Test func neitherKeyRejected() {
        let error = readError(#"{"version":1,"something":[]}"#)
        #expect(error == ImportError(field: nil, line: nil, reason: notMuse))
    }

    @Test func plainTextIsRejected() {
        let error = readError("see you at the gym")
        #expect(error == ImportError(field: nil, line: nil, reason: notMuse))
    }

    @Test func versionTwoRejected() {
        let error = readError("{\n  \"version\": 2,\n  \"workouts\": []\n}")
        #expect(error?.reason == "This file uses format version 2; this app reads version 1.")
        #expect(error?.field == "version")
        #expect(error?.line == 2)
    }

    @Test(arguments: [#""2""#, "2.0", #"" 2.0 ""#])
    func otherSpellingsOfVersionTwoRejected(version: String) {
        let error = readError("{\n  \"version\": \(version),\n  \"workouts\": []\n}")
        #expect(error?.reason == "This file uses format version 2; this app reads version 1.")
        #expect(error?.line == 2)
    }

    @Test func fractionalVersionRejected() {
        let error = readError(#"{"version": 1.5, "workouts": []}"#)
        #expect(error?.reason == "This file uses format version 1.5; this app reads version 1.")
    }

    @Test func wholeDoubleVersionOneReads() throws {
        let result = try ImportFile.read(text: #"{"version":1.0,"workouts":[]}"#)
        guard case .history = result.file else { Issue.record("Expected a history"); return }
    }

    @Test(arguments: [#""1""#, #""two""#])
    func versionThatIsNotANumberGetsTheDecoderError(version: String) {
        let error = readError("{\"version\": \(version), \"workouts\": []}")
        #expect(error?.field == "version")
        #expect(error?.reason.contains("format version") == false)
    }

    @Test func typeMismatchHasFieldAndLine() {
        // Two lines of chat, a fence line, then the JSON starts on pasted line 4.
        let text = """
        Here is your plan
        Hope it helps
        ```json
        {
          "version": 1,
          "exercises": [],
          "planDays": [
            {"name": "A", "sortOrder": 1, "exercises": [
              {"exercise": "Squat", "targetSets": "three", "restSeconds": 60}
            ]}
          ]
        }
        ```
        """
        let error = readError(text)
        #expect(error?.field == "planDays[0].exercises[0].targetSets")
        #expect(error?.reason == "expected a whole number")
        #expect(error?.line == 9)
    }

    @Test(arguments: [
        (#""targetSets": null"#, "missing value"),
        (#""targetSets": 3, "notes": 5"#, "expected text"),
        (#""targetSets": 3, "repRangeLow": true"#, "expected a whole number")
    ])
    func decodeReasonsArePlainWords(fields: String, reason: String) {
        let text = """
        {"version": 1, "exercises": [], "planDays": [
          {"name": "A", "sortOrder": 1, "exercises": [{"exercise": "Squat", "restSeconds": 60, \(fields)}]}
        ]}
        """
        #expect(readError(text)?.reason == reason)
    }

    @Test func textInNumberFieldAsksForANumber() {
        let text = """
        {"version": 1, "workouts": [{"date": "2026-03-02", "title": "A", "source": "movemate",
          "sets": [{"exercise": "Squat", "setIndex": 1, "weightKg": "heavy"}]}]}
        """
        #expect(readError(text)?.reason == "expected a number")
    }

    @Test func textInSwitchFieldAsksForTrueOrFalse() {
        let text = """
        {"version": 1, "planDays": [], "exercises": [{"name": "Squat", "primaryMuscles": [],
          "equipment": "barbell", "isUnilateral": "no", "defaultRestSeconds": 60, "formCues": []}]}
        """
        #expect(readError(text)?.reason == "expected true or false")
    }

    @Test func wrongShapeAsksForAList() {
        #expect(readError(#"{"version": 1, "workouts": 4}"#)?.reason == "expected a list")
    }

    @Test func missingKeyHasLine() {
        // `targetSets` is missing, so the line of the exercise it belongs to is used.
        let text = """
        {
          "version": 1,
          "exercises": [],
          "planDays": [
            {"name": "A", "sortOrder": 1, "exercises": [
              {"exercise": "Squat", "restSeconds": 60}
            ]}
          ]
        }
        """
        let error = readError(text)
        #expect(error?.field == "planDays[0].exercises[0].targetSets")
        #expect(error?.line == 6)
    }

    @Test func missingTopLevelKeyFallsBackToTheTopOfTheFile() {
        // A plan with no `exercises` list: the key is not in the text, so the top of the JSON is used.
        let error = readError("Plan:\n{\n  \"version\": 1,\n  \"planDays\": []\n}")
        #expect(error?.field == "exercises")
        #expect(error?.line == 2)
    }

    @Test func syntaxErrorHasLine() {
        // A missing comma after `"a": 1` on line 3 of the JSON; chat text above shifts it by one line.
        let text = "Here:\n{\n  \"version\": 1,\n  \"workouts\": []\n  \"extra\": 2\n}"
        let error = readError(text)
        #expect(error?.field == nil)
        #expect(error?.line == 5)
        #expect(error?.reason.contains("valid JSON") == true)
    }

    @Test func cutOffPasteReportsTheLastLine() {
        let error = readError("{\n  \"version\": 1,\n  \"workouts\": [")
        #expect(error?.line == 3)
        #expect(error?.reason.contains("valid JSON") == true)
    }

    // MARK: Position on the line (Muse sends everything on one line)

    /// 25 sets that read fine, written on one line.
    private let manySets = Array(repeating: #"{"exercise":"Squat","setIndex":1,"weightKg":40}"#, count: 25)
        .joined(separator: ",")

    @Test func syntaxErrorDeepInAOneLinePasteHasCharacterAndExcerpt() throws {
        let start = #"{"version":1,"workouts":[{"date":"2026-03-02","title":"A","source":"movemate","sets":["#
        // The comma between these two members is missing.
        let text = start + manySets + #",{"exercise":"Lunge" "setIndex":2}]}]}"#
        let error = try #require(readError(text))
        let missingComma = try #require(text.range(of: #""setIndex":2"#))
        let column = text.distance(from: text.startIndex, to: missingComma.lowerBound) + 1

        #expect(column > 200)
        #expect(error.line == 1)
        #expect(error.column == column)
        #expect(error.near == #"…{"exercise":"Lunge" "setIndex":2}]}]}"#)
    }

    @Test func typeErrorInAOneLinePlanPointsAtTheKey() throws {
        let text = #"{"version":1,"exercises":[],"planDays":[{"name":"Legs","sortOrder":1,"exercises":[{"exercise":"Squat","targetSets":"three","restSeconds":60}]}]}"#
        let error = try #require(readError(text))
        let key = try #require(text.range(of: #""targetSets""#))

        #expect(error.field == "planDays[0].exercises[0].targetSets")
        #expect(error.line == 1)
        #expect(error.column == text.distance(from: text.startIndex, to: key.lowerBound) + 1)
        #expect(error.near == #"…{"exercise":"Squat","targetSets":"three"…"#)
    }

    @Test func fencedPasteBelowChatKeepsLineAndColumn() throws {
        let text = "Here is your history\nHope it helps\n```json\n{\n  \"version\": 2,\n  \"workouts\": []\n}\n```"
        let error = try #require(readError(text))

        #expect(error.line == 5)
        #expect(error.column == 3)
        #expect(error.near == #"  "version": 2,"#)
    }

    @Test(arguments: ["\n", "\r\n"])
    func excerptStaysOnItsLine(newline: String) throws {
        let text = ["{", "\t\"version\": 2,", "\t\"workouts\": []", "}"].joined(separator: newline)
        let error = try #require(readError(text))

        #expect(error.column == 2)
        #expect(error.near == #" "version": 2,"#)
    }

    @Test func chatOnTheSameLineCountsTowardsTheCharacter() throws {
        let text = #"Sure: {"version":2,"workouts":[]} Enjoy"#
        let error = try #require(readError(text))

        #expect(error.column == 8)
        #expect(error.near == #"Sure: {"version":2,"workout…"#)
    }

    @Test func characterCountsEmojiAndAccentsAsOneEach() throws {
        // The flexed arm is 4 bytes and the decomposed "é" is 3, but each is one character to a person.
        let text = "{\"note\":\"\u{1F4AA}e\u{301}\" \"version\":1}"
        let error = try #require(readError(text))

        #expect(error.column == 14)
    }

    @Test func cutOffOneLinePasteShowsTheEnd() throws {
        let text = #"{"version":1,"workouts":[{"date":"2026-03-02","title":"A","sets":[{"setIndex":1"#
        let error = try #require(readError(text))

        #expect(error.line == 1)
        #expect(error.column == text.count + 1)
        #expect(error.near == "…" + text.suffix(20))
    }

    @Test func cutOffAfterAClosedObjectShowsWhatFollowsIt() throws {
        // The JSON is taken up to the last `}`, so the error is there; the excerpt still shows the rest.
        let text = #"{"version":1,"workouts":[{"title":"A"},{"title":"#
        let error = try #require(readError(text))

        #expect(error.column == 39)
        #expect(error.near?.hasSuffix(#"},{"title":"#) == true)
    }
}
