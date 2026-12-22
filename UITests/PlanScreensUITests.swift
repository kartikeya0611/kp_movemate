import XCTest

/// Walks the plan screens and attaches screenshots (manual-test aid; also catches crashes on open).
final class PlanScreensUITests: XCTestCase {
    @MainActor
    func testPlanScreens() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory"]
        app.launch()

        XCTAssertTrue(app.staticTexts["Workouts"].waitForExistence(timeout: 10))
        attach("1-home", app)

        let pull = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Day 1'")).firstMatch
        XCTAssertTrue(pull.waitForExistence(timeout: 5))
        pull.tap()
        XCTAssertTrue(app.staticTexts["Lat Pulldown"].waitForExistence(timeout: 5))
        attach("2-pull-top", app)

        app.swipeUp()
        app.swipeUp()
        attach("3-pull-bottom", app)
    }

    @MainActor
    private func attach(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
