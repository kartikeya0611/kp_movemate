import XCTest

/// The treadmill countdown on the workout screen: started from the row's minutes, stopped with a question,
/// and never ticking the row by itself. Each test starts an empty workout with the walk in a fresh store.
final class CardioUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testStartThenCancelTheTimer() throws {
        let app = startWalkWorkout()
        let start = app.buttons["start-cardio"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertFalse(start.isEnabled, "no minutes, nothing to count down")
        attachScreenshot(of: app, named: "0-no-minutes")

        let speed = app.textFields["Speed, km/h, set 1"]
        speed.tap()
        speed.typeText("5.5")
        let minutes = typeMinutes("15", in: app)
        XCTAssertTrue(start.isEnabled)
        attachScreenshot(of: app, named: "1-row-button")
        start.tap()

        let time = app.staticTexts["cardio-time"]
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        XCTAssertFalse(start.exists, "no second countdown while one runs")
        XCTAssertFalse(minutes.isEnabled, "the counting row's minutes are locked")
        XCTAssertTrue(app.staticTexts["Treadmill Incline Walk · 5.5 km/h"].exists)
        attachScreenshot(of: app, named: "2-bar")

        app.buttons["cardio-stop"].tap()
        let question = app.alerts["Stop the walk?"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        XCTAssertTrue(question.buttons["Keep walking"].exists)
        XCTAssertEqual(
            question.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Log'")).count, 0,
            "under 30 seconds there is nothing to log"
        )
        attachScreenshot(of: app, named: "3-question-early")
        question.buttons["Cancel the timer"].tap()

        XCTAssertTrue(time.waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.buttons["tick-0"].value as? String, "Not done")
        XCTAssertEqual(minutes.value as? String, "15")
        XCTAssertTrue(minutes.isEnabled)
        XCTAssertTrue(start.exists)
    }

    @MainActor
    func testTickingTheCountingRowAsksFirst() throws {
        let app = startWalkWorkout()
        typeMinutes("15", in: app)
        app.buttons["start-cardio"].tap()
        let time = app.staticTexts["cardio-time"]
        XCTAssertTrue(time.waitForExistence(timeout: 5))

        app.buttons["tick-0"].tap()
        let question = app.alerts["Stop the walk?"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.buttons["Keep walking"].tap()

        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertTrue(time.exists)
        XCTAssertEqual(app.buttons["tick-0"].value as? String, "Not done")

        // A set logged during the walk starts no rest.
        addExercise("Lat Pulldown", in: app)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Lat Pulldown'")).firstMatch.tap()
        let kilograms = app.textFields["Kilograms, set 1"]
        XCTAssertTrue(kilograms.waitForExistence(timeout: 5))
        kilograms.tap()
        kilograms.typeText("40")
        app.buttons["Next"].tap()
        app.typeText("10")
        app.buttons["Done"].firstMatch.tap()
        let strengthTick = app.buttons
            .matching(NSPredicate(format: "label == 'Tick set 1' AND identifier != 'tick-0'")).firstMatch
        strengthTick.tap()
        XCTAssertEqual(strengthTick.value as? String, "Done")
        XCTAssertTrue(time.exists)

        // The walk's bar hides any rest, so it has to go before one could be seen. Lat Pulldown rests 150 s.
        app.buttons["cardio-stop"].tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.buttons["Cancel the timer"].tap()
        XCTAssertTrue(time.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["rest-time"].waitForExistence(timeout: 3), "no rest was started")
    }

    @MainActor
    func testLogsTheMinutesWalked() throws {
        let app = startWalkWorkout()
        let minutes = typeMinutes("15", in: app)
        keepExerciseOpen(in: app)
        app.buttons["start-cardio"].tap()
        XCTAssertTrue(app.staticTexts["cardio-time"].waitForExistence(timeout: 5))

        // From 30 seconds on there is a whole minute to log.
        Thread.sleep(forTimeInterval: 31)
        app.buttons["cardio-stop"].tap()
        let log = app.alerts.buttons["Log 1 min"]
        XCTAssertTrue(log.waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "4-question-log")
        log.tap()

        XCTAssertTrue(app.staticTexts["cardio-time"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.buttons["tick-0"].value as? String, "Done")
        XCTAssertEqual(minutes.value as? String, "1")
        XCTAssertFalse(app.staticTexts["rest-time"].exists, "cardio starts no rest")
    }

    @MainActor
    func testRunningOutLeavesTheRowToTick() throws {
        let app = startWalkWorkout()
        typeMinutes("0.05", in: app)
        keepExerciseOpen(in: app)
        app.buttons["start-cardio"].tap()

        XCTAssertTrue(app.staticTexts["Walk done"].waitForExistence(timeout: 10))
        attachScreenshot(of: app, named: "5-walk-done")
        XCTAssertTrue(app.staticTexts["cardio-time"].waitForNonExistence(timeout: 5), "the bar hides")
        let tick = app.buttons["tick-0"]
        XCTAssertEqual(tick.value as? String, "Not done")
        tick.tap()
        XCTAssertEqual(tick.value as? String, "Done")
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    @MainActor
    func testTheQuestionClosesWhenTheCountdownEnds() throws {
        let app = startWalkWorkout()
        typeMinutes("0.15", in: app)
        app.buttons["start-cardio"].tap()
        app.buttons["cardio-stop"].tap()
        let question = app.alerts["Stop the walk?"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))

        XCTAssertTrue(question.waitForNonExistence(timeout: 15))
        XCTAssertFalse(app.alerts.firstMatch.exists, "no alert of any title is left")
        XCTAssertEqual(app.buttons["tick-0"].value as? String, "Not done")
    }

    // MARK: - Steps

    @MainActor
    private func startWalkWorkout() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory", "-AppleLocale", "en_US", "-AppleLanguages", "(en)"]
        app.launch()
        let empty = app.buttons["Empty Workout"]
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        for _ in 0..<4 where !empty.isHittable {
            app.swipeUp()
        }
        empty.tap()
        addExercise("Treadmill Incline Walk", in: app)
        return app
    }

    @MainActor
    private func addExercise(_ name: String, in app: XCUIApplication) {
        let add = app.buttons["Add Exercise"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let search = app.searchFields["Search exercises"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText(name)
        let row = app.buttons[name].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(search.waitForNonExistence(timeout: 5))
    }

    @MainActor
    @discardableResult
    private func typeMinutes(_ text: String, in app: XCUIApplication) -> XCUIElement {
        let minutes = app.textFields["Minutes, set 1"]
        XCTAssertTrue(minutes.waitForExistence(timeout: 5))
        minutes.tap()
        minutes.typeText(text)
        return minutes
    }

    /// A second row, so the exercise doesn't close to one line when the first is ticked.
    @MainActor
    private func keepExerciseOpen(in app: XCUIApplication) {
        app.buttons["Add Set"].tap()
        XCTAssertTrue(app.textFields["Minutes, set 2"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func attachScreenshot(of app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
