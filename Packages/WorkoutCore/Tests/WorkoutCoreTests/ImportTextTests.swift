import Testing
@testable import WorkoutCore

struct ImportTextTests {
    @Test func fencedPasteWithChatText() throws {
        let text = "Here's your plan:\n```json\n{\"version\":1}\n```\nEnjoy!"
        let result = try #require(ImportText.extractJSON(from: text))
        #expect(result.json == #"{"version":1}"#)
        #expect(result.lineOffset == 2)
    }

    @Test func bareJSON() throws {
        let result = try #require(ImportText.extractJSON(from: #"{"a":1}"#))
        #expect(result.json == #"{"a":1}"#)
        #expect(result.lineOffset == 0)
    }

    @Test func chatAroundBraces() throws {
        let result = try #require(ImportText.extractJSON(from: "Sure!\n{\"a\":1}\nThanks"))
        #expect(result.json == #"{"a":1}"#)
        #expect(result.lineOffset == 1)
    }

    @Test func noBraceIsNil() {
        #expect(ImportText.extractJSON(from: "https://example.com") == nil)
    }

    @Test func fenceWithoutLanguageTagAndMultipleLines() throws {
        let text = "Plan:\n```\n{\n  \"a\": 1\n}\n```"
        let result = try #require(ImportText.extractJSON(from: text))
        #expect(result.json == "{\n  \"a\": 1\n}")
        #expect(result.lineOffset == 2)
    }

    @Test func skipsFenceWithoutJSON() throws {
        let text = "```\nnpm run\n```\n```json\n{\"a\":1}\n```"
        let result = try #require(ImportText.extractJSON(from: text))
        #expect(result.json == #"{"a":1}"#)
        #expect(result.lineOffset == 4)
    }

    @Test func cutOffPasteKeepsTheRest() throws {
        let result = try #require(ImportText.extractJSON(from: "Here:\n{\"a\":[1,2"))
        #expect(result.json == "{\"a\":[1,2")
        #expect(result.lineOffset == 1)
    }

    @Test func windowsLineEndingsStillFindTheFence() throws {
        let text = "Sure {not json} ok\r\n```json\r\n{\"a\":1}\r\n```\r\nBye {x}"
        let result = try #require(ImportText.extractJSON(from: text))
        #expect(result.json == #"{"a":1}"#)
        #expect(result.lineOffset == 2)
    }
}
