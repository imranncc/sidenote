import XCTest

@MainActor final class WorkbookTests:XCTestCase {
    private let app=XCUIApplication()
    private var b:XCUIElementQuery {app.buttons}
    private func capture(_ name:String) {
        let shot=XCTAttachment(screenshot:XCUIScreen.main.screenshot())
        shot.name=name;shot.lifetime = .keepAlways;add(shot)
    }
    private func start(_ flags:[String]=["-fresh","-workbookFixture"]) {
        continueAfterFailure=false
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launchArguments=["-uitesting","-finger"]+flags
        app.launch()
        XCTAssertTrue(b["workbook-page"].waitForExistence(timeout:18))
    }
    private func tap(_ name:String) {
        let target=b[name].firstMatch
        XCTAssertTrue(target.waitForExistence(timeout:8),"Missing "+name)
        target.tap()
    }
    private func check(_ text:String) {
        let matches=XCTNSPredicateExpectation(predicate:NSPredicate(format:"value == %@",text),object:b["workbook-page"])
        XCTAssertEqual(XCTWaiter.wait(for:[matches],timeout:6),.completed,text)
    }
    private func draw() {
        let a=app.coordinate(withNormalizedOffset:.init(dx:0.35,dy:0.5))
        let z=app.coordinate(withNormalizedOffset:.init(dx:0.56,dy:0.52))
        a.press(forDuration:0.1,thenDragTo:z,withVelocity:.slow,thenHoldForDuration:0.1)
        XCTAssertEqual(b["undo"].value as? String,"1 strokes")
    }
    func testWriteHintAndResume() {
        start()
        check("1 of 4")
        XCTAssertFalse(b["engine-choice"].exists)
        capture("Workbook")
        draw()
        tap("toggle");tap("prepared-hint")
        XCTAssertTrue(b["workbook-layers"].waitForExistence(timeout:6))
        XCTAssertTrue(app.staticTexts["response"].firstMatch.label.contains("lower"))
        capture("OnPaper")
        tap("workbook-layers");capture("Layers");tap("remove-layer");tap("save-layers")
        XCTAssertTrue(b["workbook-layers"].waitForNonExistence(timeout:5))
        XCTAssertEqual(b["undo"].value as? String,"1 strokes")
        tap("put-on-page")
        tap("workbook-star")
        tap("workbook-next");check("2 of 4")
        XCTAssertTrue(app.staticTexts["response"].firstMatch.exists)
        XCTAssertEqual(b["undo"].value as? String,"0 strokes")
        tap("turn.Page 1");check("1 of 4")
        XCTAssertEqual(b["undo"].value as? String,"1 strokes")
        tap("workbook-page")
        XCTAssertTrue(b["sheet.Page 4"].waitForExistence(timeout:5))
        capture("Sheets")
        tap("sheet.Page 2");check("2 of 4")
        tap("workbook-insert");check("3 of 5")
        tap("workbook-previous");check("2 of 5")
        tap("workbook-previous");check("1 of 5")
        tap("home-button")
        let recent=b.matching(NSPredicate(format:"identifier BEGINSWITH 'home-page.Harbor.Tide windows'"))
        XCTAssertTrue(recent.firstMatch.waitForExistence(timeout:8));XCTAssertEqual(recent.count,1)
        XCTAssertTrue(b["home-workbook"].isHittable)
        capture("Library");recent.firstMatch.tap()
        check("1 of 5")
        app.terminate();start(["-workbookFixture"])
        check("1 of 5")
        XCTAssertEqual(b["undo"].value as? String,"1 strokes")
        XCTAssertTrue(b["workbook-layers"].exists)
        XCTAssertTrue(app.staticTexts["response"].firstMatch.exists)
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(b["workbook-page"].isHittable)
        capture("Portrait")
    }
    func testPDFAloneThenAttachMatchingGuide() {
        start(["-fresh","-pdfFixture"])
        check("1 of 4")
        tap("workbook-next");draw();tap("toggle")
        XCTAssertFalse(b["prepared-hint"].exists)
        capture("PlainPDF")
        app.terminate();start(["-workbookFixture"])
        check("2 of 4")
        XCTAssertEqual(b["undo"].value as? String,"1 strokes")
        XCTAssertTrue(b["prepared-hint"].exists)
        tap("prepared-hint")
        XCTAssertTrue(b["workbook-layers"].waitForExistence(timeout:6))
        capture("UpgradedPDF")
    }
    func testWorkbookExport() {
        start();draw();tap("toggle");tap("prepared-hint");tap("more")
        tap("Share workbook as PDF")
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout:4) || app.staticTexts.containing(NSPredicate(format:"label CONTAINS 'Tide windows'")).count>0)
        capture("ShareWorkbook")
    }
}

extension WorkbookTests {
    func testPreviewIsLocalAndOptional() throws {
        start();draw();tap("toggle")
        let inspect=b["preview-question"].firstMatch
        try XCTSkipUnless(inspect.waitForExistence(timeout:6),"This device has no local vision capability")
        inspect.tap()
        XCTAssertTrue(app.staticTexts["preview-provider"].firstMatch.waitForExistence(timeout:6))
        let switcher=app.switches["preview-current"].firstMatch
        let paper=app.descendants(matching:.any)["preview-paper"].firstMatch
        XCTAssertTrue(paper.waitForExistence(timeout:6))
        capture("WhatIsShared")
        XCTAssertTrue(switcher.waitForExistence(timeout:4))
        switcher.coordinate(withNormalizedOffset:.init(dx:0.96,dy:0.5)).tap()
        XCTAssertTrue(paper.waitForNonExistence(timeout:5))
        tap("Done")
        XCTAssertTrue(b["page-context"].firstMatch.label.contains("Text only"))
        XCTAssertFalse(app.staticTexts["response"].firstMatch.exists)
        tap("page-context")
        tap("preview-question")
        XCTAssertTrue(paper.waitForExistence(timeout:5))
        tap("Done")
        XCTAssertEqual(b["undo"].value as? String,"1 strokes")
    }
}
