import XCTest

extension XCUIApplication {
    /// Taps Finish on the open workout, then confirms in the dialog that asks.
    @MainActor
    func finishWorkout() {
        buttons["Finish"].firstMatch.tap()
        let confirm = buttons.matching(NSPredicate(format: "label == 'Finish'")).element(boundBy: 1)
        _ = confirm.waitForExistence(timeout: 3)
        if confirm.exists { confirm.tap() } else { sheets.buttons["Finish"].firstMatch.tap() }
    }
}
