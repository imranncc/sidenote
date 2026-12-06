import XCTest
@MainActor final class NotebookTests: XCTestCase {
    func testDrawing() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uitesting","-fresh","-example","-finger"]
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        XCTAssertTrue(app.buttons["undo"].firstMatch.waitForExistence(timeout:20))
        XCTAssertTrue(app.buttons["newpage"].waitForExistence(timeout:12))
        Thread.sleep(forTimeInterval:1.0)
        let p = app.coordinate(withNormalizedOffset:.init(dx:0.2,dy:0.35))
        p.press(forDuration:0.06,thenDragTo:app.coordinate(withNormalizedOffset:.init(dx:0.58,dy:0.48)))
        app.buttons["tool.Select ink"].tap()
        app.coordinate(withNormalizedOffset:.init(dx:0.16,dy:0.31)).press(forDuration:0.1,thenDragTo:app.coordinate(withNormalizedOffset:.init(dx:0.61,dy:0.5)))
        XCTAssertTrue(app.buttons["Clear selection"].waitForExistence(timeout:4))
        XCUIDevice.shared.orientation = .landscapeLeft
        snap("Selected")
        XCTAssertTrue(app.buttons["Clear selection"].exists)
        XCTAssertEqual(app.buttons["undo"].value as? String,"1 strokes")
    }
    func testFirstLaunch() {
        let a=XCUIApplication()
        a.launchArguments=["-uitesting","-fresh"]
        XCUIDevice.shared.orientation = .landscapeLeft
        a.launch()
        XCTAssertTrue(a.buttons["connect-folder"].waitForExistence(timeout:12))
        XCTAssertFalse(a.buttons["next-hint"].exists)
        XCTAssertTrue(a.buttons["open-lesson"].exists)
        snap("Welcome")
        a.buttons["search"].tap()
        XCTAssertTrue(a.buttons["add-source"].waitForExistence(timeout:6))
        snap("Load")
    }
    func snap(_ name:String) {
        Thread.sleep(forTimeInterval:0.65)
        let a=XCTAttachment(screenshot:XCUIScreen.main.screenshot());a.name=name;a.lifetime = .keepAlways;add(a)
    }
}
