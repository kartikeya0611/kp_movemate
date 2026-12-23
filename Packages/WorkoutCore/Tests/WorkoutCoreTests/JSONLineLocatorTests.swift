import Testing
@testable import WorkoutCore

struct JSONLineLocatorTests {
    /// Line numbers in the comments below are what the tests expect.
    private let plan = """
    {"version":1,
     "note":"name and planDays appear in this text",
     "planDays":[
      {"name":"Pull","exercises":[
        {"name":"Row","targetSets":3},
        {"name":"Curl",
         "targetSets":4}
      ]},
      {"name":"Push","exercises":[]}
     ]}
    """

    @Test func objectMemberLine() {
        #expect(JSONLineLocator.line(ofField: "planDays", in: plan) == 3)
        #expect(JSONLineLocator.line(ofField: "planDays[0].exercises[1].targetSets", in: plan) == 7)
        #expect(JSONLineLocator.line(ofField: "planDays[0].exercises[0].targetSets", in: plan) == 5)
    }

    @Test func arrayElementLine() {
        #expect(JSONLineLocator.line(ofField: "planDays[0]", in: plan) == 4)
        #expect(JSONLineLocator.line(ofField: "planDays[1]", in: plan) == 9)
        #expect(JSONLineLocator.line(ofField: "planDays[0].exercises[1]", in: plan) == 6)
    }

    @Test func keyInsideStringValueIsIgnored() {
        // Line 2 has "name" and "planDays" inside a string value; the real ones come later.
        #expect(JSONLineLocator.line(ofField: "planDays[0].exercises[0].name", in: plan) == 5)
        #expect(JSONLineLocator.line(ofField: "planDays[1].name", in: plan) == 9)
    }

    @Test func escapedQuoteInStringDoesNotEndIt() {
        let json = "{\"a\":\"say \\\"hi\\\", \\\"b\\\":\",\n\"b\":2}"
        #expect(JSONLineLocator.line(ofField: "b", in: json) == 2)
    }

    @Test func scalarArrayElements() {
        let json = "{\"reps\":[\n8,\n10,\n12]}"
        #expect(JSONLineLocator.line(ofField: "reps[0]", in: json) == 2)
        #expect(JSONLineLocator.line(ofField: "reps[2]", in: json) == 4)
    }

    @Test func rootIsLineOne() {
        #expect(JSONLineLocator.line(ofField: "(root)", in: plan) == 1)
    }

    @Test func unknownPathIsNil() {
        #expect(JSONLineLocator.line(ofField: "planDays[5]", in: plan) == nil)
        #expect(JSONLineLocator.line(ofField: "planDays[0].nope", in: plan) == nil)
        #expect(JSONLineLocator.line(ofField: "missing", in: plan) == nil)
    }

    @Test func lineAtOffset() {
        let json = "{\n\"a\":1,\n\"b\":2}"
        #expect(JSONLineLocator.line(atOffset: 0, in: json) == 1)
        #expect(JSONLineLocator.line(atOffset: 2, in: json) == 2)  // first char of line 2
        #expect(JSONLineLocator.line(atOffset: 9, in: json) == 3)  // first char of line 3
        #expect(JSONLineLocator.line(atOffset: 999, in: json) == 3)
    }

    @Test func nonASCIITextBeforeTheTarget() {
        let json = "{\"note\":\"caf\u{E9} \u{1F4AA}\",\n\"b\":2}"
        #expect(JSONLineLocator.line(ofField: "b", in: json) == 2)
    }

    @Test func emptyContainersDoNotDisturbPaths() {
        let json = "{\"a\":{},\"b\":[],\n\"c\":[[],\n{\"d\":1}]}"
        #expect(JSONLineLocator.line(ofField: "c", in: json) == 2)
        #expect(JSONLineLocator.line(ofField: "c[1].d", in: json) == 3)
    }

    @Test func arrayRootPath() {
        let json = "[\n{\"name\":\"A\"},\n{\"name\":\"B\"}]"
        #expect(JSONLineLocator.line(ofField: "[0].name", in: json) == 2)
        #expect(JSONLineLocator.line(ofField: "[1].name", in: json) == 3)
    }

    @Test func positionGivesTheByteWhereTheTargetStarts() throws {
        let json = "{\"n\":\"\u{1F4AA}\",\n\"reps\":[8,{\"b\":2}]}"
        let key = try #require(JSONLineLocator.position(ofField: "reps", in: json))
        #expect(key.line == 2)
        #expect(key.utf8Offset == 13)
        let element = try #require(JSONLineLocator.position(ofField: "reps[1]", in: json))
        #expect(element.utf8Offset == 23)
        let root = try #require(JSONLineLocator.position(ofField: "(root)", in: json))
        #expect(root.utf8Offset == 0)
    }
}
