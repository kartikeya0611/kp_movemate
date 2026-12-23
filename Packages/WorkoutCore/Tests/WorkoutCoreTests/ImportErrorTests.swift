import Testing
@testable import WorkoutCore

struct ImportErrorTests {
    @Test(arguments: [
        (ImportError(field: "planDays[0].name", line: 12, reason: "is empty"), "Line 12, planDays[0].name: is empty"),
        (ImportError(field: nil, line: 12, reason: "is empty"), "Line 12: is empty"),
        (ImportError(field: "planDays[0].name", line: nil, reason: "is empty"), "planDays[0].name: is empty"),
        (ImportError(field: nil, line: nil, reason: "is empty"), "is empty")
    ])
    func descriptionDropsMissingParts(error: ImportError, expected: String) {
        #expect(error.description == expected)
    }
}
