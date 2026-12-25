import XCTest

/// Opens an exercise's demo sheet and checks its tips. Never taps "Play video" or "Find on YouTube",
/// so it needs no internet.
@MainActor
final class ExerciseDemoUITests: XCTestCase {
    func testDaySheetShowsTips() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory"]
        app.launch()

        let dayOne = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Day 1'")).firstMatch
        XCTAssertTrue(dayOne.waitForExistence(timeout: 10), "Plan home has a Day 1 card")
        dayOne.tap()
        let row = app.scrollViews.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Lat Pulldown'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the day screen's Lat Pulldown row is a button")
        row.tap()

        XCTAssertTrue(app.staticTexts["Do this"].waitForExistence(timeout: 5), "tapping the row opens the demo sheet")
        for text in ["Drive elbows down toward hips", "Chest up, slight lean back",
                     "Avoid this", "Leaning far back or swinging", "Shrugging shoulders as you pull"] {
            XCTAssertTrue(app.staticTexts[text].exists, "the sheet shows: \(text)")
        }
        for title in ["Play video", "Find on YouTube"] {
            XCTAssertTrue(app.buttons[title].exists, "the sheet has a \(title) button")
        }

        app.buttons["Close"].tap()
        XCTAssertTrue(app.staticTexts["Do this"].waitForNonExistence(timeout: 5), "Close closes the sheet")
        XCTAssertTrue(app.buttons["Start Workout"].isHittable, "the day screen is back")
    }
}
