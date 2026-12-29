import XCTest

/// Opens the calendar from History over three years of made-up workouts, picks a day with two of them and
/// opens one for editing.
final class CalendarUITests: XCTestCase {
    @MainActor
    func testOpenAndEditAWorkoutFromTheCalendar() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory", "-uiTestManyWorkouts"]
        app.launch()

        tap(app.tabBars.buttons["History"], "there is a History tab", timeout: 30)
        tap(app.navigationBars.buttons["Calendar"], "History has a Calendar button")
        XCTAssertTrue(app.navigationBars["Calendar"].waitForExistence(timeout: 5), "the calendar opens")
        XCTAssertFalse(app.buttons["Next month"].isEnabled, "the current month is the last one")
        XCTAssertTrue(app.buttons["Previous month"].isEnabled, "there are earlier months")

        // The second workout of the latest day is the walk. A day's label lists what was done; a row's goes on
        // with time and length. On the 1st of a month the latest day is in the month before.
        let twoDone = app.buttons.matching(NSPredicate(format: "label ENDSWITH ', Treadmill Walk'")).firstMatch
        if !twoDone.waitForExistence(timeout: 3) {
            app.buttons["Previous month"].tap()
        }
        tap(twoDone, "the latest day has the walk")
        XCTAssertTrue(twoDone.isSelected, "the tapped day is selected")

        let rows = app.buttons.matching(identifier: "calendar-row")
        XCTAssertEqual(rows.count, 2, "a day with 2 done has two rows")
        let walk = rows.matching(NSPredicate(format: "label BEGINSWITH 'Treadmill Walk'")).firstMatch
        XCTAssertFalse(walk.label.contains("set"), "a walk says no sets")
        XCTAssertTrue(rows.firstMatch.label.contains("sets"), "a strength workout does")

        tap(walk, "the walk's row opens it")
        XCTAssertTrue(app.navigationBars["Treadmill Walk"].waitForExistence(timeout: 5), "the workout opens")
        tap(app.navigationBars.buttons["More"], "the workout has a More menu")
        tap(app.buttons["Edit"], "More has Edit")
        let done = app.navigationBars.buttons["Done"]
        tap(done, "Edit opens the workout screen")
        XCTAssertTrue(done.waitForNonExistence(timeout: 5), "the workout screen closes")

        tap(app.navigationBars.buttons.firstMatch, "the workout has a Back button")
        XCTAssertTrue(app.navigationBars["Calendar"].waitForExistence(timeout: 5), "Back returns to the calendar")

        // Another month, then back.
        let month = app.staticTexts["calendar-month"]
        let shown = month.label
        tap(app.buttons["Previous month"], "there is a month before")
        XCTAssertNotEqual(month.label, shown, "the title names another month")
        XCTAssertTrue(app.buttons["Next month"].isEnabled, "and a way forward again")
        XCTAssertGreaterThan(rows.count, 0, "opening a month selects a day with a workout")
        tap(app.buttons["Next month"], "the way forward works")
        XCTAssertEqual(month.label, shown, "and leads back to the same month")
    }

    @MainActor
    private func tap(_ element: XCUIElement, _ expectation: String, timeout: TimeInterval = 5) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Expected that \(expectation)")
        element.tap()
    }
}
