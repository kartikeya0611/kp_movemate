import XCTest

extension XCUIApplication {
    /// Taps Finish on the open workout, then confirms in the dialog that asks. The finish screen follows.
    @MainActor
    func finishWorkout() {
        buttons["Finish"].firstMatch.tap()
        let confirm = buttons.matching(NSPredicate(format: "label == 'Finish'")).element(boundBy: 1)
        _ = confirm.waitForExistence(timeout: 3)
        if confirm.exists { confirm.tap() } else { sheets.buttons["Finish"].firstMatch.tap() }
    }

    /// Skips the animation of the finish screen by a tap on the body.
    @MainActor
    func skipFinishAnimation() {
        // "Skip" while the muscles fill, "See workout" after that.
        let screen = buttons.matching(NSPredicate(format: "label IN {'Skip', 'See workout'}")).firstMatch
        XCTAssertTrue(screen.waitForExistence(timeout: 10), "finishing opens the finish screen")
        // Not the button itself: with few muscles it can be gone by now.
        coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
        XCTAssertTrue(buttons["See workout"].waitForExistence(timeout: 5), "a tap shows the end")
    }

    /// Goes through the finish screen by one of its buttons: "Done" to Plan, "See workout" to the workout in History.
    @MainActor
    func leaveFinishScreen(by button: String) {
        skipFinishAnimation()
        buttons[button].tap()
    }
}
