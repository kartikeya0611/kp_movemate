import XCTest

/// A plan from Muse, delivered by the fake inbox (`-uiTestMusePlan`), changes the plan by itself and can be undone.
final class MuseUITests: XCTestCase {
    @MainActor
    func testMusePlanIsAppliedAndUndone() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory", "-uiTestMusePlan"]
        app.launch()

        // The line and its button are one element, as VoiceOver reads them.
        let line = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Muse updated Pull'")).firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 10))
        XCTAssertTrue(line.label.contains("See changes"), line.label)
        line.tap()

        XCTAssertTrue(app.navigationBars["Plan changes"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Lat Pulldown: 3→4 sets"].exists)

        app.buttons["Undo these changes"].tap()
        XCTAssertTrue(app.staticTexts["Undo Muse's changes?"].waitForExistence(timeout: 5))
        app.buttons["Undo Changes"].tap()

        // Nothing is left to show, so the sheet closes by itself.
        let pull = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Day 1'")).firstMatch
        XCTAssertTrue(app.navigationBars["Plan changes"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(line.exists)
        pull.tap()
        let row = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH 'Lat Pulldown' AND label CONTAINS '3 sets'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Lat Pulldown row shows 3 sets")
    }
}
