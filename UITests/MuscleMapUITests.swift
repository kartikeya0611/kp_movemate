import XCTest

/// The muscle map: opened from the body on Plan and from the "Muscles" row in Progress.
@MainActor
final class MuscleMapUITests: XCTestCase {
    func testOpenFromPlanAndFromProgress() {
        let app = launchApp("-uiTestManyWorkouts")

        tap(planBody(in: app), "the body on Plan is a button", timeout: 30)
        XCTAssertTrue(app.navigationBars["Muscles"].waitForExistence(timeout: 5), "the muscle map opens")
        XCTAssertTrue(app.segmentedControls.buttons["This week"].isSelected, "it starts with this week")
        tap(app.buttons["4 weeks"], "there is a 4 weeks segment")
        XCTAssertTrue(element("Trained in 4 weeks: ", in: app).waitForExistence(timeout: 5), "the body says so")
        tap(app.navigationBars["Muscles"].buttons.firstMatch, "the map has a Back button")
        XCTAssertTrue(app.navigationBars["This week"].waitForExistence(timeout: 5), "back on Plan")
        XCTAssertTrue(app.tabBars.buttons["Plan"].isSelected)

        tap(app.tabBars.buttons["Progress"], "there is a Progress tab")
        tap(app.buttons["Muscles"], "Progress has a Muscles row", timeout: 10)
        XCTAssertTrue(app.navigationBars["Muscles"].waitForExistence(timeout: 5), "the muscle map opens")
        tap(app.navigationBars["Muscles"].buttons.firstMatch, "the map has a Back button")
        XCTAssertTrue(app.navigationBars["Progress"].waitForExistence(timeout: 5), "back on Progress")
    }

    /// The plan's first day, done this week. The numbers are counted from `plan.json` and `exercise-muscles.json`:
    /// lats 3 + 2 + 2 + 2, biceps 3 + 2 (short head only the 2), upper back 2 + 2, and so on.
    func testNumbersOfOneDay() {
        let app = launchApp("-uiTestDaysDone", "1")
        tap(planBody(in: app), "the body on Plan is a button", timeout: 10)
        XCTAssertTrue(
            element("Trained this week: rear shoulder, biceps, forearms, lats, upper back, abs", in: app)
                .waitForExistence(timeout: 5), "the body says what was trained")
        for row in [
            "Lats, 9 sets", "Biceps, 5 sets, long head 5, short head 2", "Rear shoulder, 4 sets",
            "Upper back, 4 sets", "Forearms, 2 sets", "Abs, 2 sets",
        ] {
            XCTAssertTrue(element(row, in: app).exists, row)
        }
        let rest = "Not trained yet this week, Chest, front shoulder, side shoulder, triceps, upper traps, side abs, "
            + "quads, hamstrings, glutes, inner thighs, calves"
        XCTAssertTrue(element(rest, in: app).exists, rest)

        let caption = app.staticTexts["Average sets a week"]
        XCTAssertFalse(caption.exists, "this week's numbers aren't averages")
        app.buttons["4 weeks"].tap()
        XCTAssertTrue(caption.waitForExistence(timeout: 5), "the page says the numbers are averages")
        XCTAssertTrue(element("Lats, 2.3 sets a week", in: app).waitForExistence(timeout: 5), "a week on average")
        XCTAssertTrue(element("Forearms, 0.5 sets a week", in: app).exists)
        XCTAssertTrue(element("Not trained in 4 weeks, Chest, ", in: app).exists)
    }

    func testWithoutWorkouts() {
        let app = launchApp()
        tap(app.tabBars.buttons["Progress"], "there is a Progress tab", timeout: 10)
        tap(app.buttons["Muscles"], "Progress has a Muscles row without any workout", timeout: 10)
        XCTAssertTrue(app.staticTexts["Finished workouts appear here."].waitForExistence(timeout: 5))
        XCTAssertTrue(element("Trained this week: nothing yet", in: app).exists)
    }

    private func launchApp(_ extraArguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory"] + extraArguments
        app.launch()
        return app
    }

    private func planBody(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Trained this week: '")).firstMatch
    }

    private func element(_ start: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    private func tap(_ element: XCUIElement, _ expectation: String, timeout: TimeInterval = 5) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Expected that \(expectation)")
        element.tap()
    }
}
