import XCTest

/// Opens an exercise's demo sheet and checks its tips. Never taps "Play video" or "Find on YouTube",
/// so it needs no internet.
@MainActor
final class ExerciseDemoUITests: XCTestCase {
    func testDaySheetShowsTips() throws {
        let app = launchApp()
        openDayOne(app)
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

        closeDemo(app)
        XCTAssertTrue(app.buttons["Start Workout"].isHittable, "the day screen is back")
    }

    func testWorkoutSheetKeepsTypedWeight() throws {
        let app = launchApp()
        startPull(app)
        let weight = app.textFields["Kilograms, set 1"].firstMatch
        tap(weight, "the first set has a weight box")
        weight.typeText("70")
        XCTAssertTrue(app.buttons["Next"].exists, "the keyboard is still up")

        tap(app.buttons["Lat Pulldown"].firstMatch, "the exercise's name is a button")
        expectDemo(app)
        closeDemo(app)

        XCTAssertEqual(weight.value as? String, "70", "the typed weight is still there")
        XCTAssertFalse(app.buttons["Next"].exists, "the keyboard has closed")
    }

    func testFinishedExerciseClosesAndNextOpens() throws {
        let app = launchApp()
        startPull(app)
        // A fresh store has no history, so every box is blank: fill in Lat Pulldown's 3 sets, then tick them.
        tap(app.textFields["Kilograms, set 1"].firstMatch, "the first set has a weight box")
        for set in 1...3 {
            app.typeText("70")
            app.buttons["Next"].tap()
            app.typeText("10")
            if set < 3 { app.buttons["Next"].tap() }
        }
        app.buttons["Done"].firstMatch.tap()
        for set in 1...3 {
            tap(app.buttons["Tick set \(set)"].firstMatch, "set \(set) can be ticked")
        }

        let options = app.buttons["Options for Lat Pulldown"]
        XCTAssertTrue(options.waitForNonExistence(timeout: 5), "the finished exercise closes")
        let nextOptions = app.buttons["Options for Single-Arm Cable Lat Pulldown"]
        XCTAssertTrue(nextOptions.waitForExistence(timeout: 5), "the next exercise opens")

        let picture = app.buttons["How to do Lat Pulldown"]
        scrollBelowHeader(picture, in: app)
        tap(picture, "the closed row has a demo picture")
        expectDemo(app)
        closeDemo(app)
        XCTAssertFalse(options.exists, "the row is still closed")

        let row = closedRow("Lat Pulldown", setsDone: "3 of 3", in: app)
        scrollBelowHeader(row, in: app)
        tap(row, "the closed row is a button")
        XCTAssertTrue(options.waitForExistence(timeout: 5), "tapping the row opens it again")
        XCTAssertTrue(nextOptions.waitForNonExistence(timeout: 5), "and closes the other one")
    }

    func testOnlyOneExerciseIsOpen() throws {
        let app = launchApp()
        startPull(app)
        let lat = app.buttons["Options for Lat Pulldown"]
        XCTAssertTrue(lat.waitForExistence(timeout: 5), "the first exercise is open")
        XCTAssertFalse(app.buttons["Options for Single-Arm Cable Lat Pulldown"].exists, "the second is closed")
        XCTAssertFalse(app.buttons["Options for Chest-Supported Dumbbell Row"].exists, "the third is closed")

        let weight = app.textFields["Kilograms, set 1"].firstMatch
        tap(weight, "the first set has a weight box")
        weight.typeText("70")
        // The keyboard stays up on purpose: switching exercises must keep what was typed.

        tap(closedRow("Chest-Supported Dumbbell Row", setsDone: "0 of 2", in: app), "a closed exercise is a button")
        XCTAssertTrue(app.buttons["Options for Chest-Supported Dumbbell Row"].waitForExistence(timeout: 5),
                      "tapping it opens it")
        XCTAssertTrue(lat.waitForNonExistence(timeout: 5), "and closes the first")

        let latRow = closedRow("Lat Pulldown", setsDone: "0 of 3", in: app)
        scrollBelowHeader(latRow, in: app)
        tap(latRow, "the first exercise is now a closed row")
        XCTAssertTrue(lat.waitForExistence(timeout: 5), "it opens again")
        XCTAssertEqual(weight.value as? String, "70", "with the typed weight still there")
    }

    func testPickerPictureDoesNotPick() throws {
        let app = launchApp()
        // A new, empty day, so the only Lat Pulldown it can show is the one picked here.
        XCTAssertTrue(dayOneCard(app).waitForExistence(timeout: 10), "Plan home shows the seeded days")
        tap(app.buttons["Edit Plan"], "Plan home has an Edit Plan button")
        tap(app.collectionViews.buttons["Add Day"], "Edit Plan has an Add Day button")
        let alert = app.alerts["Add Day"]
        tap(alert.textFields.firstMatch, "Add Day asks for a name")
        alert.textFields.firstMatch.typeText("Core")
        tap(alert.buttons["Add"], "the alert has an Add button")
        tap(app.collectionViews.buttons.matching(NSPredicate(format: "label CONTAINS '· Core'")).firstMatch,
            "Edit Plan lists the new Core day")
        tap(app.buttons["Add Exercise"], "Edit Day has an Add Exercise button")
        // The library is long and the list only builds what is on screen, so search for the exercise.
        let search = app.searchFields.firstMatch
        tap(search, "the exercise picker has a search box")
        search.typeText("Lat Pulldown")

        tap(app.buttons["How to do Lat Pulldown"], "the picker's row has a demo picture")
        expectDemo(app)
        closeDemo(app)
        // Not the "Add Exercise" title: it is hidden while the search box is in use.
        XCTAssertTrue(search.waitForExistence(timeout: 5), "the picker is still open")
        XCTAssertFalse(editorRow(app).exists, "nothing was added")

        tap(app.buttons["Lat Pulldown"], "the picker's row is still a button")
        XCTAssertTrue(editorRow(app).waitForExistence(timeout: 5), "tapping the row adds the exercise")
    }

    func testEditDayPicture() throws {
        let app = launchApp()
        openDayOne(app)
        tap(app.buttons["Edit Day"], "the day screen has an Edit Day button")

        tap(app.collectionViews.buttons["How to do Lat Pulldown"], "Edit Day's row has a demo picture")
        expectDemo(app)
        closeDemo(app)
        XCTAssertTrue(app.navigationBars["Edit Day"].exists, "the picture didn't open the row")

        tap(editorRow(app), "Edit Day lists Lat Pulldown")
        XCTAssertTrue(app.navigationBars["Lat Pulldown"].waitForExistence(timeout: 5),
                      "tapping the row still opens its sets and rest")
    }

    // MARK: - Steps

    private func launchApp() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory"]
        app.launch()
        return app
    }

    private func openDayOne(_ app: XCUIApplication) {
        tap(dayOneCard(app), "Plan home has a Day 1 card", timeout: 10)
    }

    private func startPull(_ app: XCUIApplication) {
        openDayOne(app)
        tap(app.buttons["Start Workout"], "the day screen has a Start Workout button")
    }

    private func expectDemo(_ app: XCUIApplication) {
        XCTAssertTrue(app.staticTexts["Do this"].waitForExistence(timeout: 5), "the demo sheet opens")
    }

    private func closeDemo(_ app: XCUIApplication) {
        // By identifier: the workout screen under the sheet has a Close button too.
        tap(app.buttons["demo-close"], "the demo sheet has a Close button")
        XCTAssertTrue(app.staticTexts["Do this"].waitForNonExistence(timeout: 5), "Close closes the sheet")
    }

    /// Scrolls the workout up until `element` is clear of the stats header.
    /// `isHittable` is true even for a row hidden under the header, so this compares positions.
    private func scrollBelowHeader(_ element: XCUIElement, in app: XCUIApplication) {
        let header = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Duration,'")).firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 5), "the workout screen has a stats header")
        for _ in 0..<5 where !(element.exists && element.frame.minY >= header.frame.maxY) {
            app.swipeDown()
        }
    }

    private func tap(_ element: XCUIElement, _ expectation: String, timeout: TimeInterval = 5) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Expected that \(expectation)")
        element.tap()
    }

    // MARK: - Elements

    private func dayOneCard(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Day 1'")).firstMatch
    }

    private func closedRow(_ name: String, setsDone: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ AND value == %@", name, "\(setsDone) sets done")).firstMatch
    }

    /// Lat Pulldown's row in Edit Day. Only lists are searched: the day screen behind the sheet has a similar row.
    private func editorRow(_ app: XCUIApplication) -> XCUIElement {
        app.collectionViews.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Lat Pulldown' AND label CONTAINS 'rest'")).firstMatch
    }
}
