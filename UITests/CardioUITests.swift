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

    /// Starting the finished walk again by mistake would forget it.
    @MainActor
    func testAFinishedWalkHasNoStartButtonUntilTicked() throws {
        let app = startWalkWorkout()
        keepExerciseOpen(in: app)
        runOutWalk(in: app)
        let start = app.buttons["start-cardio"]
        XCTAssertFalse(start.waitForExistence(timeout: 2), "the finished walk waits for its tick")

        let tick = app.buttons["tick-0"]
        tick.tap()
        XCTAssertEqual(tick.value as? String, "Done")
        tick.tap()
        XCTAssertEqual(tick.value as? String, "Not done")
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertEqual(start.label, "Start 0.05 minute countdown", "the button is back under the first row")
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

    // MARK: - Finishing with an unlogged walk

    @MainActor
    func testFinishLogsAWalkThatRanOut() throws {
        let app = startWalkWorkout()
        runOutWalk(in: app)

        app.buttons["Finish"].firstMatch.tap()
        let question = app.alerts["Your walk isn't logged yet"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        XCTAssertTrue(question.buttons["Finish without the walk"].exists)
        XCTAssertTrue(question.buttons["Keep going"].exists)
        attachScreenshot(of: app, named: "6-finish-question")
        question.buttons["Log 0.05 min and finish"].tap()
        app.leaveFinishScreen(by: "See workout")

        XCTAssertTrue(app.tabBars.buttons["History"].waitForExistence(timeout: 5))
        let selected = expectation(
            for: NSPredicate(format: "isSelected == true"), evaluatedWith: app.tabBars.buttons["History"]
        )
        wait(for: [selected], timeout: 10)
        app.navigationBars.buttons["History"].tap()
        let card = app.buttons
            .matching(NSPredicate(format: "label CONTAINS 'Treadmill Incline Walk'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "History shows the workout")
    }

    /// With another row still unticked, logging the walk is followed by the usual "Finish workout?".
    @MainActor
    func testLoggingTheWalkStillAsksAboutOtherRows() throws {
        let app = startWalkWorkout()
        keepExerciseOpen(in: app)
        runOutWalk(in: app)

        app.buttons["Finish"].firstMatch.tap()
        app.alerts.buttons["Log 0.05 min and finish"].tap()

        XCTAssertTrue(app.staticTexts["1 unticked set will be discarded."].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["tick-0"].value as? String, "Done", "the walk is logged already")
    }

    /// Two finished walks in two exercises: Finish asks about each, and Keep going forgets no answer it wasn't given.
    @MainActor
    func testFinishAsksAboutEachFinishedWalk() throws {
        let app = startWalkWorkout()
        runOutWalk(in: app)
        addExercise("Treadmill Incline Walk", in: app)
        app.buttons.matching(NSPredicate(format: "value ENDSWITH 'sets done'")).firstMatch.tap()
        runOutWalk(in: app, minutes: "0.06")

        let question = app.alerts["Your walk isn't logged yet"]
        let logFirst = question.buttons["Log 0.05 min and finish"]
        let logSecond = question.buttons["Log 0.06 min and finish"]
        app.buttons["Finish"].firstMatch.tap()
        XCTAssertTrue(logFirst.waitForExistence(timeout: 5))
        question.buttons["Finish without the walk"].tap()
        XCTAssertTrue(logSecond.waitForExistence(timeout: 5), "that answer was for the first walk only")
        attachScreenshot(of: app, named: "8-second-question")
        question.buttons["Keep going"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))

        app.buttons["Finish"].firstMatch.tap()
        XCTAssertTrue(logFirst.waitForExistence(timeout: 5), "Keep going stopped it all")
        logFirst.tap()
        XCTAssertTrue(logSecond.waitForExistence(timeout: 5))
        logSecond.tap()
        app.leaveFinishScreen(by: "See workout")
        XCTAssertTrue(app.tabBars.buttons["History"].waitForExistence(timeout: 5), "both are logged, so it finishes")
    }

    @MainActor
    func testKeepGoingLeavesTheWalkRunning() throws {
        let app = startWalkWorkout()
        typeMinutes("15", in: app)
        app.buttons["start-cardio"].tap()
        let time = app.staticTexts["cardio-time"]
        XCTAssertTrue(time.waitForExistence(timeout: 5))

        app.buttons["Finish"].firstMatch.tap()
        let question = app.alerts["Your walk isn't logged yet"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        XCTAssertEqual(
            question.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Log'")).count, 0,
            "under 30 seconds there is nothing to log"
        )
        question.buttons["Keep going"].tap()

        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertTrue(time.exists)
        XCTAssertEqual(app.buttons["tick-0"].value as? String, "Not done")
    }

    /// Unlike "Stop the walk?", this question is also asked about a walk that has ended, so it stays.
    @MainActor
    func testTheFinishQuestionStaysWhenTheCountdownEnds() throws {
        let app = startWalkWorkout()
        typeMinutes("0.15", in: app)
        app.buttons["start-cardio"].tap()
        app.buttons["Finish"].firstMatch.tap()
        let question = app.alerts["Your walk isn't logged yet"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))

        XCTAssertFalse(question.waitForNonExistence(timeout: 12))
        question.buttons["Keep going"].tap()
        XCTAssertEqual(app.buttons["tick-0"].value as? String, "Not done")
    }

    /// Discarding also ends the countdown: the next workout has no walk counting.
    @MainActor
    func testFinishWithoutTheWalkThenDiscardEndsTheCountdown() throws {
        let app = startWalkWorkout()
        typeMinutes("15", in: app)
        app.buttons["start-cardio"].tap()
        XCTAssertTrue(app.staticTexts["cardio-time"].waitForExistence(timeout: 5))

        app.buttons["Finish"].firstMatch.tap()
        app.alerts.buttons["Finish without the walk"].tap()
        let nothing = app.alerts["Nothing logged yet"]
        XCTAssertTrue(nothing.waitForExistence(timeout: 5))
        nothing.buttons["Discard"].tap()

        startEmptyWorkout(in: app)
        XCTAssertFalse(app.staticTexts["cardio-time"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testFinishWithoutTheWalkEndsTheCountdown() throws {
        let app = startWalkWorkout()
        keepExerciseOpen(in: app)
        let second = app.textFields["Minutes, set 2"]
        second.tap()
        second.typeText("5")
        app.buttons["Done"].firstMatch.tap()
        app.buttons["Tick set 2"].tap()
        typeMinutes("15", in: app)
        app.buttons["start-cardio"].tap()
        XCTAssertTrue(app.staticTexts["cardio-time"].waitForExistence(timeout: 5))

        app.buttons["Finish"].firstMatch.tap()
        app.alerts.buttons["Finish without the walk"].tap()
        XCTAssertTrue(app.staticTexts["1 unticked set will be discarded."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["cardio-time"].exists, "it counts until the workout really ends")
        app.buttons.matching(NSPredicate(format: "label == 'Finish'")).element(boundBy: 1).tap()
        app.leaveFinishScreen(by: "See workout")

        XCTAssertTrue(app.tabBars.buttons["History"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Plan"].tap()
        startEmptyWorkout(in: app)
        XCTAssertFalse(app.staticTexts["cardio-time"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testFinishAndStartAsksAboutTheWalkFirst() throws {
        let app = startWalkWorkout()
        runOutWalk(in: app)
        app.buttons["Close"].tap()

        startEmptyWorkout(in: app)
        let finishAndStart = app.buttons["Finish Workout and start an empty workout"]
        XCTAssertTrue(finishAndStart.waitForExistence(timeout: 5))
        finishAndStart.tap()
        let question = app.alerts["Your walk isn't logged yet"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        attachScreenshot(of: app, named: "7-finish-and-start-question")
        question.buttons["Keep going"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Add Exercise"].exists, "nothing was started")

        startEmptyWorkout(in: app)
        XCTAssertTrue(finishAndStart.waitForExistence(timeout: 5))
        finishAndStart.tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.buttons["Log 0.05 min and finish"].tap()

        // The new, empty workout is open, and the old one is in History.
        XCTAssertTrue(app.buttons["Add Exercise"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["tick-0"].exists)
        app.buttons["Close"].tap()
        app.tabBars.buttons["History"].tap()
        let card = app.buttons
            .matching(NSPredicate(format: "label CONTAINS 'Treadmill Incline Walk'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "the walk was kept")
    }

    // MARK: - Backups

    /// "Log … and finish" ends the workout like any other Finish, so the backups (in the fake folder) notice it.
    @MainActor
    func testAWorkoutFinishedWithItsWalkIsBackedUp() throws {
        let app = launchApp("-uiTestBackup")
        app.tabBars.buttons["History"].tap()
        let backup = app.buttons["Backup"]
        XCTAssertTrue(backup.waitForExistence(timeout: 5))
        backup.tap()
        app.buttons["Choose folder"].tap()
        let backUpNow = app.buttons["Back up now"]
        XCTAssertTrue(backUpNow.waitForExistence(timeout: 10))

        app.tabBars.buttons["Plan"].tap()
        startEmptyWorkout(in: app)
        addExercise("Treadmill Incline Walk", in: app)
        runOutWalk(in: app)
        app.buttons["Finish"].firstMatch.tap()
        let log = app.alerts.buttons["Log 0.05 min and finish"]
        XCTAssertTrue(log.waitForExistence(timeout: 5))
        log.tap()
        app.leaveFinishScreen(by: "See workout")

        // The workout's page in History, then the list.
        let list = app.navigationBars.buttons["History"]
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        list.tap()
        XCTAssertTrue(backup.waitForExistence(timeout: 5))
        backup.tap()
        // Were the workout not in a backup yet, this would make one, and the button wouldn't say so.
        XCTAssertTrue(backUpNow.waitForExistence(timeout: 5))
        backUpNow.tap()
        XCTAssertTrue(app.buttons["Up to date"].waitForExistence(timeout: 5))
    }

    // MARK: - Steps

    @MainActor
    private func startWalkWorkout() -> XCUIApplication {
        let app = launchApp()
        startEmptyWorkout(in: app)
        addExercise("Treadmill Incline Walk", in: app)
        return app
    }

    @MainActor
    private func launchApp(_ extraArguments: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-uiTestInMemory", "-uiTestEmptyWorkout", "-AppleLocale", "en_US", "-AppleLanguages", "(en)",
        ] + extraArguments
        app.launch()
        return app
    }

    @MainActor
    private func startEmptyWorkout(in app: XCUIApplication) {
        let empty = app.buttons["Empty Workout"]
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        for _ in 0..<4 where !empty.isHittable {
            app.swipeUp()
        }
        empty.tap()
    }

    /// Counts a 3 second walk to its end, leaving the row unticked.
    @MainActor
    private func runOutWalk(in app: XCUIApplication, minutes: String = "0.05") {
        typeMinutes(minutes, in: app)
        app.buttons["start-cardio"].tap()
        let time = app.staticTexts["cardio-time"]
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        XCTAssertTrue(time.waitForNonExistence(timeout: 15))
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
        // In the picker's list: the workout behind it may have the same exercise already.
        let row = app.collectionViews.buttons[name].firstMatch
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
