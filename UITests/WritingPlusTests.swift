import XCTest

@MainActor final class WritingPlusTests: XCTestCase {
    private func launch(finger: Bool = true) -> XCUIApplication {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = ["-uitesting", "-fresh"] + (finger ? ["-finger"] : [])
        app.launch()
        XCTAssertTrue(app.buttons["undo"].waitForExistence(timeout: 12))
        return app
    }

    private func reopen(_ app: XCUIApplication) {
        app.terminate()
        app.launchArguments = ["-uitesting"]
        app.launch()
        XCTAssertTrue(app.buttons["undo"].waitForExistence(timeout: 12))
    }

    private func tap(_ app: XCUIApplication, _ id: String) {
        let element = app.buttons[id].firstMatch
        XCTAssertTrue(element.exists || element.waitForExistence(timeout: 6), "Missing \(id)")
        element.tap()
    }

    private func paper(_ app: XCUIApplication, prefix: String = "Zoom ") throws -> XCUIElement {
        let items = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier IN %@", ["paper-ink", "writing-desk"]))
        return try XCTUnwrap(items.allElementsBoundByIndex.first {
            ($0.value as? String)?.hasPrefix(prefix) == true
        }, "Missing page coordinates for \(prefix). Found \(items.allElementsBoundByIndex.map { String(describing: $0.value) })")
    }

    private func numbers(_ view: XCUIElement) throws -> [Int] {
        let value = try XCTUnwrap(view.value as? String)
        return value.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
    }

    private func drag(_ source: XCUICoordinate, to target: XCUICoordinate) {
        source.press(forDuration: 0.08, thenDragTo: target, withVelocity: .slow, thenHoldForDuration: 0.15)
    }

    private func draw(_ view: XCUIElement) {
        drag(view.coordinate(withNormalizedOffset: .init(dx: 0.26, dy: 0.31)),
             to: view.coordinate(withNormalizedOffset: .init(dx: 0.59, dy: 0.55)))
    }

    private func strokes(_ count: Int, in app: XCUIApplication) {
        let undo = app.buttons["undo"]
        let expected = "\(count) strokes"
        if (undo.value as? String) != expected {
            let predicate = NSPredicate(format: "value == %@", expected)
            let changed = XCTNSPredicateExpectation(predicate: predicate, object: undo)
            XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 4), .completed)
        }
        XCTAssertEqual(undo.value as? String, expected)
    }

    private func snap(_ name: String) {
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    func testPenAndHighlighterChoicesSurviveRelaunch() throws {
        let app = launch()
        app.buttons["tool.Pen"].press(forDuration: 0.9)
        tap(app, "Fountain pen")
        XCTAssertEqual(app.buttons["tool.Pen"].value as? String, "Fountain pen")
        draw(try paper(app))
        strokes(1, in: app)
        tap(app, "Pen settings")
        let slider = app.sliders["Highlighter opacity"]
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        slider.adjust(toNormalizedSliderPosition: 0.72)
        let value = try XCTUnwrap(slider.value as? String)
        snap("PenOptions")
        tap(app, "Done")
        reopen(app)
        strokes(1, in: app)
        XCTAssertEqual(app.buttons["tool.Pen"].value as? String, "Fountain pen")
        tap(app, "Pen settings")
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        XCTAssertEqual(slider.value as? String, value)
        tap(app, "Done")
    }

    func testShapesAreRealInkWithUndoAndPersistence() throws {
        let app = launch()
        let sheet = try paper(app)
        tap(app, "tool.Shapes")
        tap(app, "Rectangle")
        draw(sheet)
        strokes(1, in: app)
        tap(app, "tool.Shapes")
        tap(app, "Arrow")
        drag(sheet.coordinate(withNormalizedOffset: .init(dx: 0.3, dy: 0.45)),
             to: sheet.coordinate(withNormalizedOffset: .init(dx: 0.68, dy: 0.62)))
        strokes(2, in: app)
        snap("InkShapes")
        tap(app, "undo")
        strokes(1, in: app)
        tap(app, "redo")
        strokes(2, in: app)
        reopen(app)
        strokes(2, in: app)
        tap(app, "tool.Eraser")
        let reopened = try paper(app)
        drag(reopened.coordinate(withNormalizedOffset: .init(dx: 0.22, dy: 0.4)),
             to: reopened.coordinate(withNormalizedOffset: .init(dx: 0.285, dy: 0.4)))
        strokes(1, in: app)
    }

    func testPencilOnlyShapesRulerAndPartialEraser() throws {
        let app = launch(finger: false)
        tap(app, "tool.Shapes")
        tap(app, "Oval")
        draw(try paper(app))
        strokes(0, in: app)
        tap(app, "ruler")
        XCTAssertEqual(app.buttons["ruler"].value as? String, "On")
        snap("Ruler")
        tap(app, "tool.Eraser")
        XCTAssertEqual(app.buttons["ruler"].value as? String, "Off")
        tap(app, "tool.Eraser")
        tap(app, "Partial")
        let slider = app.sliders["eraser-width"]
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        slider.adjust(toNormalizedSliderPosition: 0.75)
        let width = try XCTUnwrap(slider.value as? String)
        snap("Eraser")
        reopen(app)
        tap(app, "tool.Eraser")
        XCTAssertEqual(app.buttons["tool.Eraser"].value as? String, "Partial")
        tap(app, "tool.Eraser")
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        XCTAssertEqual(slider.value as? String, width)
    }

    func testMoveResizeEditDeleteAndRestoreTextBox() throws {
        let app = launch(finger: false)
        tap(app, "tool.Text box")
        let sheet = try paper(app, prefix: "Text boxes")
        let start = sheet.coordinate(withNormalizedOffset: .init(dx: 0.24, dy: 0.32))
        start.tap()
        let editor = app.textViews["box-text"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        editor.typeText("Priority inversion")
        tap(app, "box-bold")
        snap("TextEditor")
        tap(app, "box-save")
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5))
        let before = try numbers(sheet)
        XCTAssertEqual(before.count, 4)
        XCTAssertEqual(before[0], 1)
        let move = start.withOffset(.init(dx: 32, dy: 13))
        drag(move, to: move.withOffset(.init(dx: 90, dy: 95)))
        let moved = try numbers(sheet)
        XCTAssertEqual(moved.count, 4)
        XCTAssertGreaterThan(moved[1], before[1] + 30)
        XCTAssertGreaterThan(moved[2], before[2] + 30)
        let scale = sheet.frame.width / 760
        let origin = sheet.coordinate(withNormalizedOffset: .zero)
        let grip = origin.withOffset(.init(dx: CGFloat(moved[1] + moved[3]) * scale,
                                           dy: CGFloat(moved[2] + 30) * scale))
        drag(grip, to: grip.withOffset(.init(dx: 85, dy: 5)))
        let resized = try numbers(sheet)
        XCTAssertGreaterThan(resized[3], moved[3] + 30)
        snap("TextBox")
        tap(app, "undo")
        XCTAssertEqual(try numbers(sheet), moved)
        tap(app, "redo")
        XCTAssertEqual(try numbers(sheet), resized)
        reopen(app)
        tap(app, "tool.Text box")
        let restored = try paper(app, prefix: "Text boxes")
        XCTAssertEqual(try numbers(restored), resized)
        restored.coordinate(withNormalizedOffset: .zero)
            .withOffset(.init(dx: CGFloat(resized[1] + 20) * scale, dy: CGFloat(resized[2] + 12) * scale)).tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertEqual(editor.value as? String, "Priority inversion")
        tap(app, "box-delete")
        tap(app, "Delete")
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5))
        XCTAssertEqual(try numbers(restored), [0])
        tap(app, "undo")
        XCTAssertEqual(try numbers(restored), resized)
        strokes(0, in: app)
    }

    func testInkLassoMovesAStrokeWithoutMakingATutorCrop() throws {
        let app = launch()
        draw(try paper(app))
        strokes(1, in: app)
        tap(app, "tool.Lasso")
        let sheet = try paper(app, prefix: "Ink at")
        XCTAssertFalse(app.buttons["dismiss-selection"].exists)
        if #available(iOS 27.0, *) {
            tap(app, "select-all-ink")
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value ENDSWITH '1 selected'"), object: sheet)
            XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 4), .completed)
            let before = try numbers(sheet)
            XCTAssertEqual(before.last, 1)
            let center = sheet.coordinate(withNormalizedOffset: .init(dx: 0.425, dy: 0.43))
            drag(center, to: center.withOffset(.init(dx: 92, dy: 61)))
            let moved = try numbers(sheet)
            XCTAssertGreaterThan(moved[0], before[0] + 20)
            XCTAssertGreaterThan(moved[1], before[1] + 20)
            snap("Lasso")
            tap(app, "tool.Pen")
            strokes(1, in: app)
        }
        tap(app, "tool.Select ink")
        draw(try paper(app))
        XCTAssertTrue(app.buttons["dismiss-selection"].waitForExistence(timeout: 5))
        tap(app, "dismiss-selection")
        strokes(1, in: app)
    }
}

extension WritingPlusTests {
    /// The normal checks harness stages Tools/Workbooks/Scheduling.sidenote as Workbook.sidenote.
    func testWorkbookSwipeOnlyAtFit() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = ["-uitesting", "-fresh", "-workbookFixture"]
        app.launch()
        let page = app.buttons["workbook-page"]
        XCTAssertTrue(page.waitForExistence(timeout: 16))
        XCTAssertEqual(page.value as? String, "1 of 4")
        let sheet = try paper(app)
        let left = sheet.coordinate(withNormalizedOffset: .init(dx: 0.25, dy: 0.41))
        let right = sheet.coordinate(withNormalizedOffset: .init(dx: 0.68, dy: 0.42))
        drag(right, to: left)
        XCTAssertEqual(page.value as? String, "2 of 4")
        strokes(0, in: app)
        sheet.pinch(withScale: 1.9, velocity: 1.5)
        XCTAssertGreaterThan(try numbers(sheet).first ?? 0, 120)
        drag(left, to: right)
        XCTAssertEqual(page.value as? String, "2 of 4")
        tap(app, "Zoom")
        tap(app, "100%")
        drag(left, to: right)
        XCTAssertEqual(page.value as? String, "1 of 4")
        snap("WorkbookSwipe")
        strokes(0, in: app)
    }
}
