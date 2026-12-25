import XCTest

/// Changes the seeded plan by hand (Edit Plan and Edit Day) and checks that the plan screens follow.
/// Every test starts from a fresh in-memory store with Muse's five days.
@MainActor
final class PlanEditorUITests: XCTestCase {
    private let seedDayNames = ["Pull", "Push", "Legs", "Upper", "Delts + Arms"]

    func testChangeSets() throws {
        let app = launchApp()
        openDayOne(app)
        tap(app.buttons["Edit Day"], "the day screen has an Edit Day button")
        tap(editorRow("Lat Pulldown", in: app), "Edit Day lists Lat Pulldown")

        let sets = app.steppers.matching(NSPredicate(format: "label BEGINSWITH 'Sets'")).firstMatch
        XCTAssertTrue(sets.waitForExistence(timeout: 5), "the exercise editor has a Sets stepper")
        let plus = sets.buttons.matching(
            NSPredicate(format: "identifier ENDSWITH 'Increment' OR label ENDSWITH 'Increment'")).firstMatch
        tap(plus, "the Sets stepper has a + button")

        // The first button in the bar is Back; a pushed screen has no Done.
        tap(app.navigationBars["Lat Pulldown"].buttons.firstMatch, "the exercise editor has a Back button")
        tap(app.navigationBars.buttons["Done"], "Edit Day has a Done button")

        let row = dayScreenRow("Lat Pulldown", containing: "4 sets", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the day screen's Lat Pulldown row shows 4 sets")
    }

    func testBuildDayAndTrain() throws {
        let app = launchApp()
        openEditPlan(app)
        addDay(named: "Core", from: app.collectionViews.buttons["Add Day"], in: app)
        tap(dayRow("Core", in: app), "Edit Plan lists the new Core day")

        tap(app.buttons["Add Exercise"], "Edit Day has an Add Exercise button")
        // The library is long and the list only builds what is on screen, so search for the exercise.
        let search = app.searchFields.firstMatch
        tap(search, "the exercise picker has a search box")
        search.typeText("Lat Pulldown")
        tap(app.buttons["Lat Pulldown"], "the picker finds Lat Pulldown")
        XCTAssertTrue(editorRow("Lat Pulldown", in: app).waitForExistence(timeout: 5),
                      "Edit Day lists the added Lat Pulldown")

        tap(app.navigationBars["Edit Day"].buttons.firstMatch, "Edit Day has a Back button")
        tap(app.navigationBars.buttons["Done"], "Edit Plan has a Done button")

        // Day 6 is at the far end of the row of cards, which only builds the cards near the screen.
        let firstCard = dayCard("Day 1", in: app)
        XCTAssertTrue(firstCard.waitForExistence(timeout: 5), "Plan home shows the day cards")
        let cardsTop = firstCard.frame.minY + 40
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let right = origin.withOffset(CGVector(dx: app.frame.width * 0.9, dy: cardsTop))
        let left = origin.withOffset(CGVector(dx: app.frame.width * 0.1, dy: cardsTop))
        let core = dayCard("Day 6 · Core", in: app)
        for _ in 0..<10 where !(core.exists && core.isHittable) {
            right.press(forDuration: 0.05, thenDragTo: left)
        }
        tap(core, "Plan home has a Day 6 · Core card")

        tap(app.buttons["Start Workout"], "the Core day has a Start Workout button")
        XCTAssertTrue(app.buttons["Options for Lat Pulldown"].waitForExistence(timeout: 5),
                      "the workout screen shows Lat Pulldown")
    }

    func testDeleteDay() throws {
        let app = launchApp()
        openEditPlan(app)
        deleteDay("Pull", expecting: "Its 10 exercises leave the plan.", in: app)
        tap(app.navigationBars.buttons["Done"], "Edit Plan has a Done button")

        XCTAssertTrue(dayCard("Day 1 · Push", in: app).waitForExistence(timeout: 5), "Push is now Day 1")
        let pullCards = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Day ' AND label CONTAINS 'Pull'"))
        XCTAssertEqual(pullCards.count, 0, "no card still shows the deleted Pull day")
    }

    func testRefusedDayNameAsksAgain() throws {
        let app = launchApp()
        openEditPlan(app)
        tap(app.collectionViews.buttons["Add Day"], "Edit Plan has an Add Day button")

        let alert = app.alerts["Add Day"]
        let field = alert.textFields.firstMatch
        let reason = alert.staticTexts["You already have a day called Pull."]
        tap(field, "Add Day asks for a name")
        field.typeText("Pull")
        tap(alert.buttons["Add"], "the alert has an Add button")

        XCTAssertTrue(reason.waitForExistence(timeout: 5), "a taken name brings the alert back with the reason")
        XCTAssertEqual(field.value as? String, "Pull", "the refused name is still in the box")
        tap(alert.buttons["Add"], "the alert that came back has an Add button")

        XCTAssertTrue(reason.waitForExistence(timeout: 5), "the same taken name brings the alert back a second time")
        XCTAssertEqual(field.value as? String, "Pull", "the refused name is still there the second time")
        replaceText(in: field, with: "Core")
        tap(alert.buttons["Add"], "the alert that came back twice has an Add button")

        XCTAssertTrue(dayRow("Core", in: app).waitForExistence(timeout: 5), "a free name adds the day")
        XCTAssertFalse(alert.exists, "the alert stays closed once the day is added")
    }

    func testRenameSavedByDone() throws {
        let app = launchApp()
        openDayOne(app)
        tap(app.buttons["Edit Day"], "the day screen has an Edit Day button")

        // The name box is the only text box on Edit Day.
        let name = app.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5), "Edit Day has a name box")
        replaceText(in: name, with: "Back day")
        // No Return first: Done itself has to save what was typed.
        tap(app.navigationBars.buttons["Done"], "Edit Day has a Done button")

        XCTAssertTrue(app.navigationBars["Back day"].waitForExistence(timeout: 5),
                      "the day screen's title is the new name")
    }

    func testRemoveExercise() throws {
        let app = launchApp()
        openDayOne(app)
        let onDayScreen = dayScreenRow("Lat Pulldown", containing: "sets", in: app)
        XCTAssertTrue(onDayScreen.waitForExistence(timeout: 5), "Lat Pulldown is on the day before removing it")
        tap(app.buttons["Edit Day"], "the day screen has an Edit Day button")

        let row = editorRow("Lat Pulldown", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Edit Day lists Lat Pulldown")
        row.swipeLeft()
        tap(app.buttons["Remove"], "swiping an exercise shows Remove")
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), "the removed exercise leaves Edit Day")
        tap(app.navigationBars.buttons["Done"], "Edit Day has a Done button")

        let stillThere = dayScreenRow("Single-Arm Cable Lat Pulldown", containing: "sets", in: app)
        XCTAssertTrue(stillThere.waitForExistence(timeout: 5), "the day screen still shows the other exercises")
        XCTAssertFalse(onDayScreen.exists, "the day screen no longer lists Lat Pulldown")
        XCTAssertEqual(app.state, .runningForeground, "the app is still running after the removal")
    }

    func testDeleteEveryDayThenAddOne() throws {
        let app = launchApp()
        openEditPlan(app)
        for name in seedDayNames {
            deleteDay(name, in: app)
        }
        tap(app.navigationBars.buttons["Done"], "Edit Plan has a Done button")
        XCTAssertTrue(app.navigationBars["Edit Plan"].waitForNonExistence(timeout: 5), "Done closes Edit Plan")

        XCTAssertTrue(app.staticTexts["No workout days"].waitForExistence(timeout: 5),
                      "a plan without days says so")
        addDay(named: "Core", from: app.buttons["Add Day"], in: app)
        XCTAssertTrue(dayCard("Day 1 · Core", in: app).waitForExistence(timeout: 5),
                      "the day added from the empty screen has a card")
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
        tap(dayCard("Day 1", in: app), "Plan home has a Day 1 card", timeout: 10)
    }

    private func openEditPlan(_ app: XCUIApplication) {
        // Wait for the seeded plan first, so the editor doesn't open on an empty one.
        XCTAssertTrue(dayCard("Day 1", in: app).waitForExistence(timeout: 10), "Plan home shows the seeded days")
        tap(app.buttons["Edit Plan"], "Plan home has an Edit Plan button")
    }

    /// Taps `button` to open the Add Day alert, types the name and adds it.
    private func addDay(named name: String, from button: XCUIElement, in app: XCUIApplication) {
        tap(button, "there is an Add Day button")
        let alert = app.alerts["Add Day"]
        let field = alert.textFields.firstMatch
        tap(field, "Add Day asks for a name")
        field.typeText(name)
        tap(alert.buttons["Add"], "the alert has an Add button")
    }

    /// Swipes a day in Edit Plan, taps Delete and confirms. `message` is what the dialog should say, if checked.
    private func deleteDay(_ name: String, expecting message: String? = nil, in app: XCUIApplication) {
        let row = dayRow(name, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Edit Plan lists \(name)")
        row.swipeLeft()
        tap(app.collectionViews.buttons["Delete"], "swiping \(name) shows Delete")

        // The swipe button and the dialog's button are both called "Delete". The dialog is a sheet or a popover
        // depending on where it is shown; failing those, it is the one added last.
        let dialogText = app.staticTexts.matching(
            NSPredicate(format: "label == %@ OR label BEGINSWITH 'Its ' OR label == 'It has no exercises.'",
                        "Delete \(name)?")).firstMatch
        XCTAssertTrue(dialogText.waitForExistence(timeout: 5), "deleting \(name) asks first")
        if let message {
            XCTAssertTrue(app.staticTexts[message].exists, "the dialog says: \(message)")
        }
        let inSheet = app.sheets.buttons["Delete"].firstMatch
        let inPopover = app.popovers.buttons["Delete"].firstMatch
        if inSheet.exists {
            inSheet.tap()
        } else if inPopover.exists {
            inPopover.tap()
        } else {
            let deletes = app.buttons.matching(NSPredicate(format: "label == 'Delete'"))
            XCTAssertGreaterThan(deletes.count, 0, "the dialog for \(name) has a Delete button")
            deletes.element(boundBy: deletes.count - 1).tap()
        }
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), "\(name) leaves Edit Plan once the delete is confirmed")
    }

    private func tap(_ element: XCUIElement, _ expectation: String, timeout: TimeInterval = 5) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Expected that \(expectation)")
        element.tap()
    }

    /// Deletes what is in a text box and types `text` instead.
    private func replaceText(in field: XCUIElement, with text: String) {
        let old = field.value as? String ?? ""
        // Tapping near the right edge puts the cursor after the last letter.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + text)
        XCTAssertEqual(field.value as? String, text, "the box holds only the new text")
    }

    // MARK: - Elements

    /// A day's card on Plan home. `title` is the start of its label, such as "Day 1 · Push".
    private func dayCard(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    /// A day's row in Edit Plan. Only lists are searched, because the cards behind the sheet have similar labels.
    private func dayRow(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.collectionViews.buttons.matching(NSPredicate(format: "label CONTAINS %@", "· \(name)")).firstMatch
    }

    /// An exercise's row in Edit Day. Only lists are searched, because the day screen's rows behind the sheet
    /// have similar labels.
    private func editorRow(_ exercise: String, in app: XCUIApplication) -> XCUIElement {
        app.collectionViews.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS 'rest'", exercise)).firstMatch
    }

    /// An exercise's row on the day screen. Only scroll views are searched, because Edit Day's rows in front of it
    /// have similar labels.
    private func dayScreenRow(_ exercise: String, containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.scrollViews.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", exercise, text)).firstMatch
    }
}
