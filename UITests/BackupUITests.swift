import XCTest

/// Sets up backups in the app's fake folder, gets stopped ones going again, and has a folder refused. Apple's folder
/// picker is never opened.
@MainActor
final class BackupUITests: XCTestCase {
    func testSetUpAndBackUp() {
        let app = launchApp("-uiTestBackup")
        tap(app.tabBars.buttons["History"], "there is a History tab")
        tap(app.buttons["Backup"], "History has a Backup button, also without workouts")

        XCTAssertTrue(app.staticTexts["Keep your workouts safe"].waitForExistence(timeout: 5))
        XCTAssertFalse(row("Last backup", in: app).exists, "nothing is set up yet")
        tap(app.buttons["Choose folder"], "the screen has a Choose folder button")

        let last = row("Last backup", in: app)
        XCTAssertTrue(last.waitForExistence(timeout: 5), "choosing a folder sets backups up")
        wait(for: last, toContain: "Today")
        wait(for: row("In iCloud", in: app), toContain: "Yes")
        wait(for: row("Folder", in: app), toContain: "Workout Backups")

        // Nothing has changed since, and the button says so for 2 seconds.
        tap(app.buttons["Back up now"], "the screen has a Back up now button")
        XCTAssertTrue(app.buttons["Up to date"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Back up now"].waitForExistence(timeout: 5))
    }

    func testStoppedLine() {
        let app = launchApp("-uiTestBackupStopped")
        // The line and its button are one element, as VoiceOver reads them.
        let line = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Backups have stopped'")).firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 15), "the Plan tab says that backups have stopped")
        XCTAssertTrue(line.label.contains("Fix"), line.label)
        line.tap()

        let problem = row("No backup since", in: app)
        XCTAssertTrue(problem.waitForExistence(timeout: 5), "Fix opens the Backup screen")
        XCTAssertTrue(problem.label.contains("The folder can't be found. Choose it again."), problem.label)
        XCTAssertFalse(app.buttons["Back up now"].exists, "it wouldn't help")
        tap(app.buttons["Choose folder"], "the screen has a Choose folder button")

        wait(for: row("Last backup", in: app), toContain: "Today")
        XCTAssertFalse(problem.exists, "it works again")
        tap(app.tabBars.buttons["Plan"], "there is a Plan tab")
        XCTAssertTrue(app.buttons["Muse"].waitForExistence(timeout: 5))
        XCTAssertTrue(line.waitForNonExistence(timeout: 5), "the line is gone")
    }

    func testRefusedFolder() {
        let app = launchApp("-uiTestBackupRefused")
        tap(app.tabBars.buttons["History"], "there is a History tab")
        tap(app.buttons["Backup"], "History has a Backup button")
        tap(app.buttons["Choose folder"], "the screen has a Choose folder button")
        let folder = row("Folder", in: app)
        wait(for: row("In iCloud", in: app), toContain: "Yes")

        // Another folder, which isn't taken. The one before still works, so nothing else changes.
        folder.tap()
        let refusal = app.staticTexts["The folder couldn't be used. Choose it again, or another one."]
        XCTAssertTrue(refusal.waitForExistence(timeout: 5), "the screen says why nothing happened")
        XCTAssertTrue(folder.label.contains("Workout Backups"), folder.label)
        XCTAssertTrue(row("In iCloud", in: app).label.contains("Yes"))
        XCTAssertFalse(row("No backup since", in: app).exists, "backups haven't stopped")
        XCTAssertTrue(app.buttons["Back up now"].exists)

        app.navigationBars["Backup"].buttons.firstMatch.tap()
        tap(app.buttons["Backup"], "the back button leads to History")
        XCTAssertTrue(folder.waitForExistence(timeout: 5))
        XCTAssertFalse(refusal.exists, "it goes when the screen closes")
    }

    // MARK: - Steps

    private func launchApp(_ backups: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory", backups]
        app.launch()
        return app
    }

    /// A row of the screen. Its name and what it says are one element, as VoiceOver reads them.
    private func row(_ start: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    private func tap(_ element: XCUIElement, _ message: String) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), message)
        element.tap()
    }

    private func wait(for element: XCUIElement, toContain text: String) {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: 10)
        XCTAssertEqual(result, .completed, "expected \(text)")
    }
}
