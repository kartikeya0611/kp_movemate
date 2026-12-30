import XCTest

/// The screen after Finish: skipping its animation, and where its two buttons lead.
@MainActor
final class FinishUITests: XCTestCase {
    func testSkipThenDoneShowsPlanWithTheTick() {
        let app = launchApp()
        logOneSetOfPull(in: app)
        app.finishWorkout()
        app.skipFinishAnimation()

        XCTAssertTrue(app.staticTexts["Pull done"].exists, "the screen names the workout")
        // Plan, under it, says "Lats" too, but can't be reached.
        XCTAssertTrue(app.staticTexts.matching(identifier: "Lats").allElementsBoundByIndex.contains(where: \.isHittable),
                      "and what it trained")
        let details = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' · 1 set'")).firstMatch
        XCTAssertTrue(details.exists, "and how long and how much")
        // They are hidden from VoiceOver too, which a UI test can't see.
        XCTAssertFalse(app.tabBars.buttons["History"].isHittable, "the tabs under it can't be reached")

        // Pull was started from its day's screen; Done goes back to the top.
        app.buttons["Done"].tap()
        XCTAssertTrue(app.navigationBars["This week"].waitForExistence(timeout: 5), "Done shows Plan")
        XCTAssertTrue(app.tabBars.buttons["Plan"].isSelected)
        XCTAssertTrue(app.buttons["Day 1 · Pull, done this week"].waitForExistence(timeout: 5), "Pull has its tick")
        XCTAssertFalse(app.buttons["See workout"].exists, "the finish screen is closed")
    }

    func testSeeWorkoutOpensItInHistory() {
        let app = launchApp()
        logOneSetOfPull(in: app)
        app.finishWorkout()
        app.leaveFinishScreen(by: "See workout")

        XCTAssertTrue(app.navigationBars["Pull"].waitForExistence(timeout: 5), "the workout opens")
        XCTAssertTrue(app.tabBars.buttons["History"].isSelected, "in History")
        tap(app.navigationBars.buttons["History"], "Back leads to the list")
        let cards = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Pull' AND label CONTAINS 'Lat Pulldown'"))
        XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(cards.count, 1, "it was saved once")
    }

    func testTheAnimationEndsByItself() {
        let app = launchApp()
        logOneSetOfPull(in: app)
        app.finishWorkout()
        XCTAssertTrue(app.staticTexts["Pull done"].waitForExistence(timeout: 15), "without a tap")
        tap(app.buttons["Done"], "and Done works")
        XCTAssertTrue(app.navigationBars["This week"].waitForExistence(timeout: 5))
    }

    func testCardioAloneHasNothingToFill() {
        let app = launchApp("-uiTestEmptyWorkout")
        tap(app.buttons["Empty Workout"], "tests can start an empty workout", timeout: 10)
        tap(app.buttons["Add Exercise"], "it takes exercises")
        let search = app.searchFields["Search exercises"]
        tap(search, "the picker has a search box")
        search.typeText("Treadmill Incline Walk")
        tap(app.collectionViews.buttons["Treadmill Incline Walk"].firstMatch, "the picker finds the walk")
        let minutes = app.textFields["Minutes, set 1"]
        tap(minutes, "the walk has a minutes box")
        minutes.typeText("20")
        app.buttons["Done"].firstMatch.tap()
        tap(app.buttons["tick-0"], "the walk has a tick")
        app.finishWorkout()

        XCTAssertTrue(app.staticTexts["Workout done"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Skip"].exists, "nothing fills")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS ' set'")).firstMatch.exists,
                       "a walk says no sets")
        tap(app.buttons["Done"], "the screen has a Done button")
        XCTAssertTrue(app.navigationBars["This week"].waitForExistence(timeout: 5))
    }

    func testDiscardingShowsNothing() {
        let app = launchApp()
        tap(app.buttons["Start Pull"], "Plan offers the first day", timeout: 10)
        tap(app.buttons["Finish"].firstMatch, "the workout can be finished")
        tap(app.alerts["Nothing logged yet"].buttons["Discard"], "with nothing ticked it can only be discarded")

        XCTAssertTrue(app.buttons["Start Pull"].waitForExistence(timeout: 5), "Plan is back, with Pull still to do")
        XCTAssertFalse(app.buttons["See workout"].waitForExistence(timeout: 2))
    }

    /// A file sent to the app must neither cover the finish screen nor get lost.
    func testAFileWaitsForTheFinishScreen() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "plan-\(UUID().uuidString).json")
        try Data("""
            {"version": 1, "exercises": [], "planDays": [{"name": "Pull", "sortOrder": 1, "exercises": [
              {"exercise": "Lat Pulldown", "targetSets": 4, "repRangeLow": 8, "repRangeHigh": 12, "restSeconds": 150}
            ]}]}
            """.utf8).write(to: file)
        addTeardownBlock { try FileManager.default.removeItem(at: file) }
        let app = launchApp()
        logOneSetOfPull(in: app)
        app.finishWorkout()
        app.skipFinishAnimation()

        // Not `app.open`, which starts the app anew.
        XCUIDevice.shared.system.open(file)
        let preview = app.staticTexts["Plan from Muse: 1 day"]
        XCTAssertFalse(preview.waitForExistence(timeout: 3), "the file waits")
        XCTAssertTrue(app.staticTexts["Pull done"].exists, "the finish screen is still there")
        tap(app.buttons["Done"], "the finish screen can be closed")
        XCTAssertTrue(preview.waitForExistence(timeout: 5), "then the file opens")
    }

    // MARK: - Steps

    private func launchApp(_ extraArguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory"] + extraArguments
        app.launch()
        return app
    }

    /// 70 kg × 10 in the first row of Day 1, started from its own screen.
    private func logOneSetOfPull(in app: XCUIApplication) {
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Day 1'")).firstMatch,
            "Plan has a Day 1 card", timeout: 10)
        tap(app.buttons["Start Pull"], "the day has a Start Pull button")
        let kilograms = app.textFields["Kilograms, set 1"].firstMatch
        tap(kilograms, "the first row has a kg box")
        kilograms.typeText("70")
        app.buttons["Next"].tap()
        app.typeText("10")
        app.buttons["Done"].firstMatch.tap()
        tap(app.buttons["tick-0"], "the first row has a tick")
    }

    private func tap(_ element: XCUIElement, _ expectation: String, timeout: TimeInterval = 5) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Expected that \(expectation)")
        element.tap()
    }
}
