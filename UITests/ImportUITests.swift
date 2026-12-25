import UIKit
import XCTest

/// Pastes a one-day plan from "Muse", checks the preview, imports it and checks the day.
final class ImportUITests: XCTestCase {
    /// Day 1 (Pull) cut down to Lat Pulldown, with one set more than the seed plan.
    private let oneDayPlan = """
    {"version": 1, "exercises": [], "planDays": [
      {"name": "Pull", "sortOrder": 1, "exercises": [
        {"exercise": "Lat Pulldown", "targetSets": 4, "repRangeLow": 8, "repRangeHigh": 12,
         "restSeconds": 150, "notes": ""}
      ]}
    ]}
    """

    @MainActor
    func testPasteOneDayPlan() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory"]
        app.launch()

        // The empty Plan screen has a second button with this name, so take the first.
        let importButton = app.buttons["Import from Muse"].firstMatch
        XCTAssertTrue(importButton.waitForExistence(timeout: 10))
        UIPasteboard.general.string = oneDayPlan
        importButton.tap()

        // The system's Paste button counts as permission, so there is no prompt.
        let paste = app.buttons["Paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 5))
        paste.tap()

        // The changed day is folded; open it to see the line.
        XCTAssertTrue(app.staticTexts["Plan from Muse: 1 day"].waitForExistence(timeout: 5))
        app.buttons["Pull"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Lat Pulldown: 3→4 sets"].waitForExistence(timeout: 5))
        let notInFile = app.staticTexts.matching(NSPredicate(format: "label ==[c] 'Not in this file'")).firstMatch
        for _ in 0..<3 where !notInFile.exists { app.swipeUp() }
        XCTAssertTrue(notInFile.exists)

        app.buttons["Import"].tap()
        let ok = app.alerts["Import finished"].buttons["OK"]
        XCTAssertTrue(ok.waitForExistence(timeout: 5))
        ok.tap()

        let pull = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Day 1'")).firstMatch
        XCTAssertTrue(pull.waitForExistence(timeout: 5))
        pull.tap()
        let row = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH 'Lat Pulldown' AND label CONTAINS '4 sets'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Lat Pulldown row shows 4 sets")
    }
}
