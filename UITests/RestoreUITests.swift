import XCTest

/// The Welcome screen of a new app, and restoring from it and from the Backup screen. The app's fake folder holds three
/// made-up backups: a good one with only the plan, a good one with a workout and a body weight, and the newest, which
/// is damaged. Apple's folder picker is never opened.
@MainActor
final class RestoreUITests: XCTestCase {
    private let planDays = ["Pull", "Push", "Legs", "Upper", "Delts + Arms"]

    func testRestore() {
        let app = launchApp()
        XCTAssertTrue(app.staticTexts["Welcome"].waitForExistence(timeout: 10), "a new app asks first")
        XCTAssertTrue(app.staticTexts["Used Workout before? Bring everything back from your backup."].exists)
        XCTAssertTrue(app.buttons["Start new"].exists)
        XCTAssertFalse(app.tabBars.firstMatch.exists, "nothing is loaded yet")

        tap(app.buttons["Restore from backup"], "Welcome offers a restore")
        expectPreview(in: app)
        XCTAssertFalse(app.buttons["Start new"].exists)
        app.buttons["Restore"].tap()
        finishRestore(in: app)

        XCTAssertTrue(app.tabBars.buttons["Plan"].isSelected)
        expectRestoredData(in: app)

        // The folder is the backup folder now.
        tap(app.tabBars.buttons["History"], "there is a History tab")
        tap(app.buttons["Backup"], "History has a Backup button")
        XCTAssertTrue(row("Folder", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(row("Folder", in: app).label.contains("Workout Backups"))
    }

    func testOlderBackup() {
        let app = launchApp()
        tap(app.buttons["Restore from backup"], "Welcome offers a restore")
        expectPreview(in: app)
        tap(app.buttons["Older backups"], "the folder has another good one")
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS '0 workouts'")).firstMatch, "the list has it")

        let older = row("Backup, ", in: app)
        XCTAssertTrue(older.waitForExistence(timeout: 10), "the older one is shown, and not called the newest")
        XCTAssertEqual(row("Workouts", in: app).label, "Workouts, 0")
        XCTAssertEqual(row("Last workout", in: app).label, "Last workout, None")
        app.buttons["Restore"].tap()
        XCTAssertTrue(app.staticTexts["0 workouts, 5 plan days and 0 body weights."].waitForExistence(timeout: 20))
    }

    func testStartNewThenRestore() {
        let app = launchApp()
        startNew(in: app)
        openBackup(in: app)
        XCTAssertTrue(app.staticTexts["Keep your workouts safe"].waitForExistence(timeout: 5))

        tap(app.buttons["Restore from backup"], "nothing can be lost yet, so a restore is offered")
        expectPreview(in: app)
        XCTAssertFalse(app.buttons["Start new"].exists, "the app is in use already")
        XCTAssertFalse(app.tabBars.firstMatch.exists, "no tab may show what is about to be replaced")
        app.buttons["Restore"].tap()
        finishRestore(in: app)
        expectRestoredData(in: app)
    }

    func testCancel() {
        let app = launchApp()
        tap(app.buttons["Restore from backup"], "Welcome offers a restore")
        expectPreview(in: app)
        tap(app.buttons["Cancel"], "the preview can be left")
        XCTAssertTrue(app.staticTexts["Welcome"].waitForExistence(timeout: 5), "it leads back to the question")

        startNew(in: app)
        openBackup(in: app)
        tap(app.buttons["Restore from backup"], "nothing can be lost yet, so a restore is offered")
        expectPreview(in: app)
        tap(app.buttons["Cancel"], "the preview can be left")

        XCTAssertTrue(app.staticTexts["Keep your workouts safe"].waitForExistence(timeout: 5),
                      "it leads back to the Backup screen, and no folder was taken")
        XCTAssertTrue(app.buttons["Restore from backup"].waitForExistence(timeout: 5), "it can be done again")
        app.navigationBars["Backup"].buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["No Workouts Yet"].waitForExistence(timeout: 5))
        expectEachPlanDayOnce(in: app)
    }

    /// Opening a folder in iCloud Drive can take for ever. Nobody may be stuck there, nor pulled back to it later.
    func testFolderThatNeverAnswers() {
        let app = launchApp("-uiTestSilentFolder")
        let isLooking = app.staticTexts["Looking for backups…"]
        tap(app.buttons["Restore from backup"], "Welcome offers a restore")
        XCTAssertTrue(isLooking.waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Welcome"].waitForExistence(timeout: 3), "it leads back at once")

        startNew(in: app)
        openBackup(in: app)
        tap(app.buttons["Restore from backup"], "nothing can be lost yet, so a restore is offered")
        XCTAssertTrue(isLooking.waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Keep your workouts safe"].waitForExistence(timeout: 3), "it leads back at once")
        XCTAssertTrue(app.tabBars.firstMatch.exists)
    }

    // MARK: - Steps

    private func launchApp(_ more: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory", "-uiTestWelcome"] + more
        app.launch()
        return app
    }

    private func startNew(in app: XCUIApplication) {
        tap(app.buttons["Start new"], "Welcome offers to start new")
        XCTAssertTrue(app.tabBars.buttons["Plan"].waitForExistence(timeout: 10), "the app opens")
        expectEachPlanDayOnce(in: app)
    }

    private func openBackup(in app: XCUIApplication) {
        tap(app.tabBars.buttons["History"], "there is a History tab")
        XCTAssertTrue(app.staticTexts["No Workouts Yet"].waitForExistence(timeout: 5))
        tap(app.buttons["Backup"], "History has a Backup button")
    }

    /// The newest good backup, and why it isn't the newest file.
    private func expectPreview(in app: XCUIApplication) {
        XCTAssertTrue(row("Newest backup", in: app).waitForExistence(timeout: 30), "a good backup is found")
        XCTAssertEqual(row("Workouts", in: app).label, "Workouts, 1")
        XCTAssertTrue(row("Last workout", in: app).label.hasPrefix("Last workout, Push, "))
        XCTAssertEqual(row("Plan days", in: app).label, "Plan days, 5")
        XCTAssertEqual(row("Body weights", in: app).label, "Body weights, 1")
        let skipped = app.staticTexts.matching(NSPredicate(
            format: "label BEGINSWITH 'The backup from ' AND label ENDSWITH %@", " can't be used. This backup is damaged."))
        XCTAssertEqual(skipped.count, 1, "the damaged one is named, with its reason")
    }

    private func finishRestore(in app: XCUIApplication) {
        XCTAssertTrue(app.staticTexts["Everything is back"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["1 workout, 5 plan days and 1 body weight."].exists)
        XCTAssertTrue(app.staticTexts["To use Muse, connect it again."].exists)
        XCTAssertFalse(app.buttons["Choose backup folder"].exists, "the folder is in iCloud Drive")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 5), "Done opens the app")
    }

    private func expectRestoredData(in app: XCUIApplication) {
        tap(app.tabBars.buttons["History"], "there is a History tab")
        let workouts = app.buttons.matching(NSPredicate(format: "label CONTAINS 'kg' AND label CONTAINS 'min'"))
        XCTAssertTrue(workouts.firstMatch.waitForExistence(timeout: 5), "History has the workout")
        XCTAssertEqual(workouts.count, 1)
        XCTAssertTrue(workouts.firstMatch.label.hasPrefix("Push"), workouts.firstMatch.label)

        tap(app.tabBars.buttons["Progress"], "there is a Progress tab")
        let weight = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Body weight'")).firstMatch
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        XCTAssertTrue(weight.label.contains("70.5 kg"), weight.label)

        expectEachPlanDayOnce(in: app)
    }

    /// Looked up in Edit Plan, whose list shows all days at once.
    private func expectEachPlanDayOnce(in app: XCUIApplication) {
        tap(app.tabBars.buttons["Plan"], "there is a Plan tab")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Day 1'")).firstMatch
            .waitForExistence(timeout: 10), "the plan has its days")
        tap(app.buttons["Edit Plan"], "Plan has an Edit Plan button")
        let rows = app.collectionViews.buttons.matching(NSPredicate(format: "label CONTAINS '· '"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        for name in planDays {
            let days = app.collectionViews.buttons.matching(NSPredicate(format: "label CONTAINS %@", "· \(name)"))
            XCTAssertEqual(days.count, 1, "\(name) is there once")
        }
        tap(app.navigationBars.buttons["Done"], "Edit Plan has a Done button")
    }

    /// A row of the screen. Its name and what it says are one element, as VoiceOver reads them.
    private func row(_ start: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    private func tap(_ element: XCUIElement, _ message: String) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), message)
        element.tap()
    }
}
