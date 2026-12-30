import XCTest

/// The Plan tab: what is done this week, what is next, and starting or resuming it from there.
@MainActor
final class PlanWeekUITests: XCTestCase {
    func testFinishedDayIsDoneAndTheNextOneIsOffered() {
        let app = launchApp()
        tap(app.buttons["Start Pull"], "Plan offers the first day", timeout: 10)
        XCTAssertTrue(app.navigationBars["Pull"].waitForExistence(timeout: 5), "it starts at once")

        let kilograms = app.textFields["Kilograms, set 1"].firstMatch
        tap(kilograms, "the first row has a kg box")
        kilograms.typeText("70")
        app.buttons["Next"].tap()
        app.typeText("10")
        app.buttons["Done"].firstMatch.tap()
        tap(app.buttons["tick-0"], "the first row has a tick")
        app.finishWorkout()
        app.leaveFinishScreen(by: "Done")

        tap(app.tabBars.buttons["Plan"], "the workout screen closes")
        XCTAssertTrue(app.buttons["Day 1 · Pull, done this week"].waitForExistence(timeout: 5), "Pull is done")
        XCTAssertTrue(app.buttons["Day 2 · Push, next"].exists, "Push is next")
        XCTAssertTrue(app.buttons["Start Push"].exists, "Plan offers Push")
        XCTAssertFalse(app.buttons["Start Pull"].exists)
        XCTAssertTrue(app.buttons["week-row"].label.hasPrefix("This week, workouts on "), app.buttons["week-row"].label)
        let body = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH 'Trained this week: lats. Next: chest, '")).firstMatch
        XCTAssertTrue(body.exists, "the body says what was trained and what is next")
    }

    func testUnfinishedWorkoutIsResumedFromPlan() {
        let app = launchApp("-uiTestDaysDone", "1")
        tap(app.buttons["Start Push"], "Plan offers the second day", timeout: 10)
        tap(app.navigationBars["Push"].buttons["Close"], "the workout can be closed")

        let resume = app.buttons["resume-bar"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5), "Plan shows the Resume bar")
        let starts = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start '"))
        XCTAssertEqual(starts.count, 0, "the running day isn't offered a second time")
        resume.tap()
        XCTAssertTrue(app.navigationBars["Push"].waitForExistence(timeout: 5), "the bar opens the workout")
    }

    func testAnotherUnfinishedWorkoutAsksFirst() {
        let app = launchApp()
        tap(app.buttons["Day 3 · Legs"], "Plan has a Legs card", timeout: 10)
        tap(app.buttons["Start Legs"], "any day can be started from its screen")

        let kilograms = app.textFields["Kilograms, set 1"].firstMatch
        tap(kilograms, "the first row has a kg box")
        kilograms.typeText("70")
        app.buttons["Next"].tap()
        app.typeText("10")
        app.buttons["Done"].firstMatch.tap()
        tap(app.buttons["tick-0"], "the first row has a tick")
        tap(app.navigationBars["Legs"].buttons["Close"], "the workout can be closed")
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 5), "the day's own button resumes it")
        tap(app.navigationBars["Legs"].buttons.firstMatch, "the day has a Back button")

        XCTAssertTrue(app.buttons["resume-bar"].waitForExistence(timeout: 5), "Plan shows the Resume bar")
        tap(app.buttons["Start Pull"], "and still offers the next day")
        XCTAssertTrue(app.staticTexts["Legs is still in progress"].waitForExistence(timeout: 5), "but asks first")

        // Legs is then done and Pull is still next, so the button that asked goes away as Pull opens.
        tap(app.buttons["Finish Legs and start Pull"], "the question offers to finish Legs")
        XCTAssertTrue(app.navigationBars["Pull"].waitForExistence(timeout: 5), "the new workout opens")
        tap(app.navigationBars["Pull"].buttons["Close"], "the new workout can be closed")
        XCTAssertTrue(app.buttons["Day 3 · Legs, done this week"].waitForExistence(timeout: 5), "Legs was finished")
    }

    func testWeekRowOpensTheCalendar() {
        let app = launchApp("-uiTestDaysDone", "1")
        tap(app.buttons["week-row"], "Plan has a week row", timeout: 10)
        XCTAssertTrue(app.navigationBars["Calendar"].waitForExistence(timeout: 5), "the calendar opens")
        // Monday can be in the month before.
        let row = app.buttons["calendar-row"].firstMatch
        if !row.waitForExistence(timeout: 3) { app.buttons["Previous month"].tap() }
        tap(row, "the calendar lists the workout")
        XCTAssertTrue(app.navigationBars["Pull"].waitForExistence(timeout: 5), "the workout opens")

        tap(app.navigationBars["Pull"].buttons.firstMatch, "the workout has a Back button")
        tap(app.navigationBars["Calendar"].buttons.firstMatch, "the calendar has a Back button")
        XCTAssertTrue(app.navigationBars["This week"].waitForExistence(timeout: 5), "back on Plan")
        XCTAssertTrue(app.tabBars.buttons["Plan"].isSelected)
    }

    func testWeekDoneOffersNothing() {
        let app = launchApp("-uiTestDaysDone", "5")
        XCTAssertTrue(app.staticTexts["Week done"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start '")).count, 0)
    }

    func testThereIsNoEmptyWorkoutButton() {
        let app = launchApp()
        XCTAssertTrue(app.buttons["Muse"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Edit Plan"].exists)
        XCTAssertFalse(app.buttons["Empty Workout"].exists)
    }

    private func launchApp(_ extraArguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory"] + extraArguments
        app.launch()
        return app
    }

    private func tap(_ element: XCUIElement, _ expectation: String, timeout: TimeInterval = 5) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Expected that \(expectation)")
        element.tap()
    }
}
