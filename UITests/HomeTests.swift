import XCTest

@MainActor final class HomeTests: XCTestCase {
    private func launch(_ orientation: UIDeviceOrientation = .landscapeLeft) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        XCUIDevice.shared.orientation = orientation
        app.launchArguments = ["-uitesting", "-home", "-fresh"]
        app.launch()
        XCTAssertTrue(app.buttons["home-course.Harbor"].waitForExistence(timeout: 14))
        return app
    }

    private func tap(_ id: String, _ app: XCUIApplication) {
        let button = app.buttons[id].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 7), "Missing \(id)")
        button.tap()
    }

    private func snap(_ name: String) {
        let photo = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        photo.name = name
        photo.lifetime = .keepAlways
        add(photo)
    }

    func testColdLaunchAndReturnBothOrientations() {
        let app = launch()
        XCTAssertFalse(app.buttons["undo"].exists)
        XCTAssertFalse(app.buttons["home-page.Harbor.Tide notes"].exists)
        XCTAssertTrue(app.buttons["home-page.Harbor.Notes 1"].isHittable)
        snap("Home")
        tap("home-course.Harbor", app)
        XCTAssertTrue(app.buttons["undo"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["pages"].label.contains("Notes 1"))
        tap("home-button", app)
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.buttons["home-create"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["home-tutor"].isHittable)
        XCTAssertTrue(app.buttons["home-page.Harbor.Notes 1"].isHittable)
        snap("HomePortrait")
        tap("home-new-page", app)
        XCTAssertTrue(app.buttons["pages"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["pages"].label.contains("Notes 2"))
        tap("home-button", app)
        tap("home-page.Harbor.Notes 1", app)
        XCTAssertTrue(app.buttons["pages"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["pages"].label.contains("Notes 1"))
    }

    func testCreateSearchAndSwitchAfterRelaunch() {
        let app = launch()
        tap("home-new-page", app)
        tap("home-button", app)
        tap("home-create", app)
        let title = app.textFields["course-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 6))
        title.tap()
        title.typeText("Astronomy")
        tap("save-course", app)
        XCTAssertTrue(app.buttons["pages"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["pages"].label.contains("Astronomy"))
        tap("home-button", app)
        XCTAssertTrue(app.buttons["home-page.Astronomy.Notes 1"].waitForExistence(timeout: 4))
        app.terminate()
        app.launchArguments = ["-uitesting", "-home"]
        app.launch()
        XCTAssertTrue(app.buttons["home-course.Astronomy"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["home-page.Harbor.Notes 2"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["home-page.Astronomy.Notes 1"].exists)
        XCTAssertLessThan(app.buttons["home-page.Astronomy.Notes 1"].frame.minX,
                          app.buttons["home-page.Harbor.Notes 2"].frame.minX)
        snap("HomeCourses")
        tap("home-actions.Harbor", app)
        tap("Sources", app)
        XCTAssertTrue(app.navigationBars["Harbor sources"].waitForExistence(timeout: 6))
        tap("Done", app)
        tap("home-button", app)
        let field = app.textFields["home-search"]
        field.tap()
        field.typeText("No matching course")
        XCTAssertFalse(app.buttons["home-course.Harbor"].exists)
        tap("home-clear", app)
        XCTAssertTrue(app.buttons["home-course.Astronomy"].waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Notes 2")
        XCTAssertFalse(app.buttons["home-course.Astronomy"].exists)
        XCTAssertFalse(app.buttons["home-page.Astronomy.Notes 1"].exists)
        tap("home-page.Harbor.Notes 2", app)
        XCTAssertTrue(app.buttons["pages"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["pages"].label.contains("Harbor"))
        XCTAssertTrue(app.buttons["pages"].label.contains("Notes 2"))
        tap("home-button", app)
        tap("home-course.Astronomy", app)
        XCTAssertTrue(app.buttons["pages"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["pages"].label.contains("Astronomy"))
    }

    func testSettingsLibraryAndReview() {
        let app = launch()
        tap("home-tutor", app)
        XCTAssertTrue(app.buttons["provider.apple"].waitForExistence(timeout: 6))
        tap("Done", app)
        tap("home-sources.Harbor", app)
        XCTAssertTrue(app.buttons["add-source"].waitForExistence(timeout: 6))
        tap("Done", app)
        tap("home-button", app)
        tap("home-review.Harbor", app)
        XCTAssertTrue(app.navigationBars["Review"].waitForExistence(timeout: 6))
        tap("Done", app)
        tap("home-button", app)
        XCTAssertTrue(app.buttons["home-course.Harbor"].waitForExistence(timeout: 6))
    }
}
