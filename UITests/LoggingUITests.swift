import XCTest

/// Logs one set of Pull from a fresh in-memory store, finishes, and checks the History card.
final class LoggingUITests: XCTestCase {
    @MainActor
    func testLogFirstSetAndFinish() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory"]
        app.launch()

        // Open Day 1 (Pull) and start the workout.
        let pull = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Day 1'")).firstMatch
        XCTAssertTrue(pull.waitForExistence(timeout: 10))
        pull.tap()
        let start = app.buttons["Start Workout"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()

        // A fresh store has no history, so the first row is blank: type weight and reps before the tick works.
        let tick = app.buttons["tick-0"]
        XCTAssertTrue(tick.waitForExistence(timeout: 5))
        XCTAssertFalse(tick.isEnabled, "blank row can't be ticked")
        let kg = app.textFields["Kilograms, set 1"].firstMatch
        kg.tap()
        kg.typeText("70")
        app.buttons["Next"].tap()
        app.typeText("10")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(tick.isEnabled)
        tick.tap()

        // Ticking a set starts the rest countdown.
        let rest = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Rest'")).firstMatch
        XCTAssertTrue(rest.waitForExistence(timeout: 5), "rest bar appears after the tick")

        // Finish and confirm.
        app.buttons["Finish"].firstMatch.tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == 'Finish'")).element(boundBy: 1)
        _ = confirm.waitForExistence(timeout: 3)
        if confirm.exists { confirm.tap() } else { app.sheets.buttons["Finish"].firstMatch.tap() }

        // The app lands on the new workout's History detail; going back shows the Pull card.
        XCTAssertTrue(app.tabBars.buttons["History"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["History"].isSelected)
        app.navigationBars.buttons["History"].tap()
        // The card's label starts with the workout's title and lists its exercises. The detail screen sliding away
        // has a "Lat Pulldown" button of its own, which doesn't start with "Pull".
        let card = app.buttons
            .matching(NSPredicate(format: "label BEGINSWITH 'Pull' AND label CONTAINS 'Lat Pulldown'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "History shows a Pull card")
    }
}
