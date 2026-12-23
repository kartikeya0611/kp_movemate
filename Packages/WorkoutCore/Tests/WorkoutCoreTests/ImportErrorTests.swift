import Testing
@testable import WorkoutCore

struct ImportErrorTests {
    @Test(arguments: [
        (ImportError(field: "planDays[0].name", line: 12, reason: "is empty"), "Line 12, planDays[0].name: is empty"),
        (ImportError(field: nil, line: 12, reason: "is empty"), "Line 12: is empty"),
        (ImportError(field: "planDays[0].name", line: nil, reason: "is empty"), "planDays[0].name: is empty"),
        (ImportError(field: nil, line: nil, reason: "is empty"), "is empty"),
        (ImportError(field: "version", line: 1, reason: "is empty", column: 13000, near: "abc"),
         "Line 1, character 13000, version: is empty. Near: \"abc\""),
        (ImportError(field: nil, line: 1, reason: "is empty", column: 5, near: "abc"),
         "Line 1, character 5: is empty. Near: \"abc\""),
        (ImportError(field: nil, line: 1, reason: "is empty", column: 5), "Line 1, character 5: is empty"),
        (ImportError(field: nil, line: nil, reason: "is empty", near: "abc"), "is empty. Near: \"abc\""),
        (ImportError(field: nil, line: nil, reason: "Is it empty?", near: "abc"), "Is it empty? Near: \"abc\""),
        (ImportError(field: nil, line: nil, reason: "Check here.", near: "abc"), "Check here. Near: \"abc\"")
    ])
    func descriptionDropsMissingParts(error: ImportError, expected: String) {
        #expect(error.description == expected)
    }
}
