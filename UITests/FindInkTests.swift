import XCTest

@MainActor final class FindInkTests:XCTestCase {
    /// The PDF contains no occurrence of this word. Each straight segment
    /// goes through the native canvas, the drawing file and the Find command.
    func testSearchOnPaper() {
        continueAfterFailure=false
        let a=XCUIApplication()
        a.launchArguments=["-uitesting","-fresh","-workbookFixture","-finger"]
        XCUIDevice.shared.orientation = .portrait
        a.launch()
        XCTAssertTrue(a.buttons["workbook-page"].waitForExistence(timeout:14))
        let origin=a.coordinate(withNormalizedOffset:.init(dx:0.27,dy:0.64))
        let step=a.frame.width*0.082
        func point(_ x:CGFloat,_ y:CGFloat)->XCUICoordinate {origin.withOffset(.init(dx:x*step,dy:y*step))}
        func line(_ x:CGFloat,_ y:CGFloat,_ u:CGFloat,_ v:CGFloat){
            point(x,y).press(forDuration:0.04,thenDragTo:point(u,v),withVelocity:.slow,thenHoldForDuration:0.06)
        }
        // M A T H
        line(0,1.35,0,0);line(0,0,0.52,0.8);line(0.52,0.8,1.02,0);line(1.02,0,1.02,1.35)
        line(1.28,1.35,1.79,0);line(1.79,0,2.31,1.35);line(1.5,0.84,2.1,0.84)
        line(2.41,0,3.44,0);line(2.93,0,2.93,1.35)
        line(3.71,0,3.71,1.35);line(4.64,0,4.64,1.35);line(3.71,0.68,4.64,0.68)
        let shot=XCTAttachment(screenshot:XCUIScreen.main.screenshot())
        shot.name="Lettering";shot.lifetime = .keepAlways;add(shot)
        a.buttons["workbook-page"].tap()
        let ink=a.buttons["find-ink"]
        XCTAssertTrue(ink.waitForExistence(timeout:10))
        ink.tap()
        let result=a.staticTexts.matching(NSPredicate(format:"label BEGINSWITH 'Searching handwriting'")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout:14))
        let field=a.searchFields.firstMatch
        field.tap();field.typeText("MATH")
        XCTAssertTrue(a.buttons["sheet.Page 1"].waitForExistence(timeout:5))
        XCTAssertFalse(a.buttons["sheet.Page 2"].exists)
        let hit=XCTAttachment(screenshot:XCUIScreen.main.screenshot())
        hit.name="InkMatch";hit.lifetime = .keepAlways;add(hit)
        ink.tap()
        XCTAssertTrue(a.buttons["sheet.Page 1"].waitForNonExistence(timeout:5))
    }
}
