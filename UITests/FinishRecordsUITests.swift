import XCTest

/// The records card on the screen after Finish.
/// The earlier workout is the made-up one of `-uiTestDaysDone`: Pull, done this week.
@MainActor
final class FinishRecordsUITests: XCTestCase {
    func testABeatenWeightShowsAsARecord() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory", "-uiTestDaysDone", "1"]
        app.launch()

        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Day 1'")).firstMatch,
            "Plan has a Day 1 card", timeout: 10)
        tap(app.buttons["Start Pull"], "the day has a Start Pull button")
        // Filled with last time's 20 kg × 10. Tapping near the right edge puts the cursor after the last digit.
        let kilograms = app.textFields["Kilograms, set 1"].firstMatch
        XCTAssertTrue(kilograms.waitForExistence(timeout: 5), "the first row has a kg box")
        XCTAssertEqual(kilograms.value as? String, "20", "it shows last time's weight")
        kilograms.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        kilograms.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2) + "22.5")
        app.buttons["Done"].firstMatch.tap()
        tap(app.buttons["tick-0"], "the first row has a tick")
        app.finishWorkout()
        app.skipFinishAnimation()

        XCTAssertTrue(app.staticTexts["1 new record"].waitForExistence(timeout: 5), "the card has its heading")
        let result = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS 'Lat Pulldown' AND label CONTAINS '22.5 kg × 10' AND label CONTAINS '+2.5 kg'"))
        XCTAssertTrue(result.firstMatch.exists, "with the exercise, its result and its gain")
    }

    private func tap(_ element: XCUIElement, _ expectation: String, timeout: TimeInterval = 5) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Expected that \(expectation)")
        element.tap()
    }
}
