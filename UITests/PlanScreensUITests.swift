import XCTest

/// Walks the plan screens and attaches screenshots (manual-test aid; also catches crashes on open).
final class PlanScreensUITests: XCTestCase {
    @MainActor
    func testPlanScreens() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory"]
        app.launch()

        XCTAssertTrue(app.navigationBars["This week"].waitForExistence(timeout: 10))
        attach("1-home", app)

        let pull = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Day 1'")).firstMatch
        XCTAssertTrue(pull.waitForExistence(timeout: 5))
        pull.tap()
        // The whole row is one button; its label starts with the exercise's name.
        let row = app.scrollViews.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Lat Pulldown'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        attach("2-pull-top", app)

        app.swipeUp()
        app.swipeUp()
        attach("3-pull-bottom", app)
    }

    /// The drawing at the top of a day's screen says to VoiceOver what the day trains.
    @MainActor
    func testDayScreenSaysWhatItTrains() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory"]
        app.launch()

        let legs = app.buttons["Day 3 · Legs"]
        XCTAssertTrue(legs.waitForExistence(timeout: 10))
        legs.tap()
        XCTAssertTrue(app.navigationBars["Legs"].waitForExistence(timeout: 5))
        let drawing = app.descendants(matching: .any)["Day 3 · Legs. Trains quads, hamstrings, glutes, inner thighs, calves"]
        XCTAssertTrue(drawing.waitForExistence(timeout: 5), "VoiceOver can reach the drawing")
    }

    @MainActor
    private func attach(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
