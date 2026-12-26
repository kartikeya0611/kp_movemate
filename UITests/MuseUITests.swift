import XCTest

/// Plans from Muse, delivered by the app's fake inbox: a change, which is applied by itself and can be undone, and
/// a suggestion to remove a day, which has to be answered.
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

    @MainActor
    func testRemovingTheSuggestedDayAndUndo() {
        let app = openRemovalQuestion()
        app.buttons["Remove"].tap()

        // Answered: the sheet stays and shows what changed.
        XCTAssertTrue(app.staticTexts["Day removed"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Remove"].exists)
        XCTAssertFalse(app.buttons["Keep"].exists)
        app.buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["Plan changes"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(card("Legs", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(card("Push", in: app).exists)

        // It can still be undone from the Muse sheet once the line is gone.
        app.buttons["Muse"].tap()
        let undo = app.buttons["Undo"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        undo.tap()
        app.buttons["Undo Changes"].tap()
        XCTAssertTrue(undo.waitForNonExistence(timeout: 5))
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(card("Push", in: app).waitForExistence(timeout: 5))
    }

    @MainActor
    func testKeepingTheSuggestedDay() {
        let app = openRemovalQuestion()
        app.buttons["Keep"].tap()

        // Nothing is left to show, so the sheet closes by itself.
        XCTAssertTrue(app.navigationBars["Plan changes"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(card("Push", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(removalLine(in: app).exists)
    }

    /// Launches the app with a plan that suggests removing Push, and opens the question from the Plan tab.
    @MainActor
    private func openRemovalQuestion() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory", "-uiTestMuseRemoval"]
        app.launch()
        XCTAssertTrue(removalLine(in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(card("Push", in: app).exists, "Nothing is removed before the user answers")
        removalLine(in: app).tap()
        XCTAssertTrue(app.buttons["Remove"].waitForExistence(timeout: 5))
        return app
    }

    @MainActor
    private func removalLine(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Muse suggests removing Push'")).firstMatch
    }

    /// A day's card on the Plan tab, whatever its number. Only the first two or three exist, because the row is lazy.
    @MainActor
    private func card(_ day: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Day ' AND label CONTAINS %@", "· \(day)")).firstMatch
    }
}
