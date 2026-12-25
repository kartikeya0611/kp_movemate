import XCTest

/// Finishes a workout and finds it on the Progress tab; adds, corrects and deletes a body weight.
/// Every test starts from a fresh in-memory store with Muse's five days and no history.
@MainActor
final class ProgressUITests: XCTestCase {
    func testFinishedWorkoutShowsUp() throws {
        let app = launchApp()
        tap(app.tabBars.buttons["Progress"], "there is a Progress tab")
        XCTAssertTrue(element("Finish a workout", in: app).waitForExistence(timeout: 5),
                      "Progress says what to do while there is no workout")

        logOneSetOfLatPulldown(in: app)

        tap(app.tabBars.buttons["Progress"], "there is a Progress tab")
        XCTAssertTrue(element("No new records", in: app).waitForExistence(timeout: 5),
                      "a first workout has no records")
        tap(button("All exercises", in: app), "Progress links to All exercises")
        tap(button("Lat Pulldown", in: app), "the day's list has Lat Pulldown")

        let first = element("First time", in: app)
        XCTAssertTrue(first.waitForExistence(timeout: 5), "done once reads First time")
        XCTAssertTrue(first.label.contains("70 kg × 10"), "the set is shown, got: \(first.label)")
    }

    func testBodyWeight() throws {
        let app = launchApp()
        tap(app.tabBars.buttons["Progress"], "there is a Progress tab")
        let link = button("Body weight", in: app)
        XCTAssertTrue(link.waitForExistence(timeout: 5), "Progress has a Body weight row without any workout")
        XCTAssertTrue(link.label.contains("Add"), "the row says Add, got: \(link.label)")

        // Add 80.4.
        link.tap()
        tap(app.navigationBars.buttons["Add"], "the body weight screen has a + button")
        let save = app.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), "the form has a Save button")
        XCTAssertFalse(save.isEnabled, "an empty weight can't be saved")
        let weight = app.textFields["Weight, kilograms"]
        tap(weight, "the form has a Weight box")
        weight.typeText("80.4")
        saveAndWait(save)
        XCTAssertTrue(row("80.4 kg", in: app).waitForExistence(timeout: 5), "the list shows the new entry")
        goBack(in: app)
        waitForLabel(of: link, toContain: "80.4 kg")

        // Correct it to 80.
        link.tap()
        tap(row("80.4 kg", in: app), "the list shows the entry")
        XCTAssertTrue(weight.waitForExistence(timeout: 5), "tapping the row opens the form")
        XCTAssertEqual(weight.value as? String, "80.4")
        // Tapping near the right edge puts the cursor after the last digit.
        weight.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        weight.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + "80")
        XCTAssertEqual(weight.value as? String, "80", "the box holds only the new weight")
        saveAndWait(save)
        let corrected = row("80 kg", in: app)
        XCTAssertTrue(corrected.waitForExistence(timeout: 5), "the list shows the corrected weight")

        // Delete it. A long swipe deletes at once; a shorter one shows the button.
        corrected.swipeLeft()
        let delete = app.buttons["Delete"]
        if delete.waitForExistence(timeout: 3) { delete.tap() }
        XCTAssertTrue(corrected.waitForNonExistence(timeout: 5), "the entry is gone")
        goBack(in: app)
        waitForLabel(of: link, toContain: "Add")
    }

    // MARK: - Steps

    private func launchApp() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory"]
        app.launch()
        return app
    }

    /// Day 1 (Pull), 70 kg × 10 in the first row, then Finish. Ends on the History tab.
    private func logOneSetOfLatPulldown(in app: XCUIApplication) {
        tap(app.tabBars.buttons["Plan"], "there is a Plan tab")
        tap(button("Day 1", in: app), "Plan home has a Day 1 card")
        tap(app.buttons["Start Workout"], "the day has a Start Workout button")
        let kilograms = app.textFields["Kilograms, set 1"].firstMatch
        tap(kilograms, "the first row has a kg box")
        kilograms.typeText("70")
        app.buttons["Next"].tap()
        app.typeText("10")
        app.buttons["Done"].firstMatch.tap()
        tap(app.buttons["tick-0"], "the first row has a tick")

        app.buttons["Finish"].firstMatch.tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == 'Finish'")).element(boundBy: 1)
        _ = confirm.waitForExistence(timeout: 3)
        if confirm.exists { confirm.tap() } else { app.sheets.buttons["Finish"].firstMatch.tap() }
        XCTAssertTrue(app.tabBars.buttons["History"].waitForExistence(timeout: 5), "the workout screen closes")
    }

    /// The form has the same title as the screen under it, so the next step waits until it has closed.
    private func saveAndWait(_ save: XCUIElement) {
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5), "Save closes the form")
    }

    private func goBack(in app: XCUIApplication) {
        tap(app.navigationBars["Body weight"].buttons["Progress"], "the body weight screen has a Back button")
    }

    // MARK: - Finding things

    private func button(_ start: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    /// A row of the body weight list: "26 Dec, 80.4 kg". The row on the tab ends the same way.
    private func row(_ weight: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(
            NSPredicate(format: "label ENDSWITH %@ AND NOT label BEGINSWITH 'Body weight'", ", " + weight)).firstMatch
    }

    private func element(_ start: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    private func tap(_ element: XCUIElement, _ message: String) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), message)
        element.tap()
    }

    private func waitForLabel(of element: XCUIElement, toContain text: String) {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: 5)
        XCTAssertEqual(result, .completed, "expected \(text)")
    }
}
