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

    /// Imports made-up past workouts, looks at their cards in History, then takes the import back.
    @MainActor
    func testUndoAHistoryImportWithItsCardsLoaded() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory", "-uiTestManyWorkouts"]
        app.launch()

        // Today's date, so that they are at the top of History.
        let date = DateFormatter()
        date.locale = Locale(identifier: "en_US_POSIX")
        date.dateFormat = "yyyy-MM-dd"
        let workouts = ["Made-up One", "Made-up Two"].map { title in
            """
            {"date": "\(date.string(from: .now))", "title": "\(title)", "source": "movemate", "sets": [
              {"exercise": "Lat Pulldown", "setIndex": 0, "weightKg": 40, "reps": 10}
            ]}
            """
        }

        let muse = app.buttons["Muse"]
        XCTAssertTrue(muse.waitForExistence(timeout: 30))
        UIPasteboard.general.string = "{\"version\": 1, \"workouts\": [\(workouts.joined(separator: ","))]}"
        muse.tap()
        let paste = app.buttons["Paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 5))
        paste.tap()
        let confirm = app.buttons["Import"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        let ok = app.alerts["Import finished"].buttons["OK"]
        XCTAssertTrue(ok.waitForExistence(timeout: 5))
        ok.tap()

        app.tabBars.buttons["History"].tap()
        let imported = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Made-up'"))
        XCTAssertTrue(imported.firstMatch.waitForExistence(timeout: 10), "History shows the imported cards")

        app.tabBars.buttons["Plan"].tap()
        XCTAssertTrue(muse.waitForExistence(timeout: 5))
        muse.tap()
        let undo = app.buttons["Undo"].firstMatch
        for _ in 0..<3 where !(undo.exists && undo.isHittable) { app.swipeUp() }
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "the import can be undone")
        undo.tap()
        let really = app.buttons["Undo Import"]
        XCTAssertTrue(really.waitForExistence(timeout: 5))
        really.tap()
        app.buttons["Done"].firstMatch.tap()

        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 5))
        XCTAssertTrue(imported.firstMatch.waitForNonExistence(timeout: 5), "the imported cards are gone")
        let walk = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Treadmill Walk'")).firstMatch
        XCTAssertTrue(walk.waitForExistence(timeout: 5), "the other cards are still there")
    }

    @MainActor
    func testPasteOneDayPlan() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory"]
        app.launch()

        let importButton = app.buttons["Muse"]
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
