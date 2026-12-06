import XCTest

/// All cases use the isolated Debug notebook and start on an empty sheet.
/// The viewport reports its center in paper coordinates, independent of iPad size.
@MainActor final class ViewportTests: XCTestCase {
    private struct Position {
        let percent, x, y: CGFloat
    }

    private func launch() -> XCUIApplication {
        let a = XCUIApplication()
        XCUIDevice.shared.orientation = .landscapeLeft
        a.launchArguments = ["-uitesting", "-fresh"]
        a.launch()
        XCTAssertTrue(a.buttons["undo"].waitForExistence(timeout: 15))
        return a
    }

    private func reopen(_ app: XCUIApplication) {
        app.terminate()
        app.launchArguments = ["-uitesting"]
        app.launch()
        XCTAssertTrue(app.buttons["undo"].waitForExistence(timeout: 15))
    }

    private func paper(_ app: XCUIApplication) throws -> XCUIElement {
        // The UIKit canvas may be presented as a scroll view or as the
        // enclosing SwiftUI representable, depending on the iPadOS release.
        let candidates = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier IN %@", ["paper-ink", "writing-desk"]))
        XCTAssertTrue(candidates.firstMatch.waitForExistence(timeout: 8))
        return try XCTUnwrap(candidates.allElementsBoundByIndex.first {
            ($0.value as? String)?.hasPrefix("Zoom ") == true
        }, "Missing viewport position. Found \(candidates.allElementsBoundByIndex.map { $0.identifier })")
    }

    private func position(_ view: XCUIElement) throws -> Position {
        let value = try XCTUnwrap(view.value as? String)
        let parts = value.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        let numbers = try XCTUnwrap(parts.count == 3 ? parts : nil, "Unexpected paper position: \(value)")
        return Position(percent: CGFloat(numbers[0]), x: CGFloat(numbers[1]), y: CGFloat(numbers[2]))
    }

    private func move(_ view: XCUIElement, from: CGVector, to: CGVector) {
        let start = view.coordinate(withNormalizedOffset: from)
        let end = view.coordinate(withNormalizedOffset: to)
        start.press(forDuration: 0.08, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.13)
    }

    private func chooseZoom(_ app: XCUIApplication, _ percent: Int) throws {
        app.buttons["Zoom"].firstMatch.tap()
        let choice = app.buttons["\(percent)%"].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
        XCTAssertEqual(try position(paper(app)).percent, CGFloat(percent), accuracy: 1)
    }

    private func snap(_ name: String) {
        let item = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        item.name = name
        item.lifetime = .keepAlways
        add(item)
    }

    func testPinchAndOneFingerNavigation() throws {
        let app = launch()
        let sheet = try paper(app)
        let start = try position(sheet)
        XCTAssertEqual(start.percent, 100, accuracy: 1)
        XCTAssertEqual(start.x, 380, accuracy: 3)
        sheet.pinch(withScale: 2, velocity: 1.8)
        let enlarged = try position(sheet)
        XCTAssertGreaterThan(enlarged.percent, 130)
        XCTAssertEqual(enlarged.x, start.x, accuracy: 42)
        XCTAssertEqual(enlarged.y, start.y, accuracy: 42)

        // Move the viewport diagonally away from the page origin, then pinch
        // around that new location. Top-left scaling fails both center checks.
        move(sheet, from: .init(dx: 0.70, dy: 0.72), to: .init(dx: 0.40, dy: 0.43))
        let moved = try position(sheet)
        XCTAssertGreaterThan(moved.x, enlarged.x + 35)
        XCTAssertGreaterThan(moved.y, enlarged.y + 35)
        sheet.pinch(withScale: 1.55, velocity: 1.3)
        let closer = try position(sheet)
        XCTAssertGreaterThan(closer.percent, moved.percent + 15)
        XCTAssertEqual(closer.x, moved.x, accuracy: 35)
        XCTAssertEqual(closer.y, moved.y, accuracy: 35)
        snap("Zoomed")
        sheet.pinch(withScale: 0.55, velocity: -1.6)
        XCTAssertLessThan(try position(sheet).percent, closer.percent - 15)
        XCTAssertEqual(app.buttons["undo"].value as? String, "0 strokes")
    }

    func testSmallPageAndReset() throws {
        let app = launch()
        try chooseZoom(app, 50)
        let reduced = try position(paper(app))
        XCTAssertEqual(reduced.x, 380, accuracy: 3)
        XCTAssertEqual(reduced.y, 520, accuracy: 3)
        snap("ZoomOut")
        try chooseZoom(app, 100)
        XCTAssertEqual(try position(paper(app)).x, 380, accuracy: 3)
        XCTAssertEqual(app.buttons["undo"].value as? String, "0 strokes")
    }

    func testSelectionIsAlignedAndCanBeClosed() throws {
        let app = launch()
        try chooseZoom(app, 200)
        let sheet = try paper(app)
        move(sheet, from: .init(dx: 0.7, dy: 0.7), to: .init(dx: 0.53, dy: 0.44))
        let select = app.buttons["tool.Select ink"]
        let close = app.buttons["dismiss-selection"]
        func drawBox() {
            select.tap()
            move(sheet, from: .init(dx: 0.22, dy: 0.29), to: .init(dx: 0.68, dy: 0.64))
            XCTAssertTrue(close.waitForExistence(timeout: 5))
            XCTAssertTrue(close.isHittable)
        }
        drawBox()
        XCTAssertEqual(close.frame.midX, sheet.frame.minX + sheet.frame.width * 0.68, accuracy: 20)
        XCTAssertEqual(close.frame.midY, sheet.frame.minY + sheet.frame.height * 0.29, accuracy: 20)
        snap("CloseSelection")
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 4))
        drawBox()
        sheet.coordinate(withNormalizedOffset: .init(dx: 0.82, dy: 0.81)).tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 4))
        drawBox()
        app.buttons["toggle"].tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 4))
        XCTAssertEqual(app.buttons["undo"].value as? String, "0 strokes")
    }

    func testResizeTutorPersistsAndKeepsFocus() throws {
        let app = launch()
        try chooseZoom(app, 200)
        let handle = app.descendants(matching: .any)["split-handle"].firstMatch
        XCTAssertTrue(handle.waitForExistence(timeout: 8))
        func railWidth() throws -> Int {
            let value = try XCTUnwrap(handle.value as? String)
            return try XCTUnwrap(Int(value.prefix(while: { $0.isNumber })))
        }
        let sheet = try paper(app)
        let initial = try railWidth()
        let before = try position(sheet)
        let oldWidth = sheet.frame.width
        let center = handle.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        center.press(forDuration: 0.09, thenDragTo: center.withOffset(.init(dx: -165, dy: 0)))
        let after = try position(sheet)
        let expanded = try railWidth()
        XCTAssertGreaterThan(expanded, initial + 100)
        XCTAssertLessThan(sheet.frame.width, oldWidth - 100)
        XCTAssertEqual(before.x, after.x, accuracy: 5)
        XCTAssertEqual(before.y, after.y, accuracy: 5)
        XCTAssertEqual(after.percent, 200, accuracy: 1)
        snap("WideTutor")
        reopen(app)
        XCTAssertTrue(handle.waitForExistence(timeout: 6))
        XCTAssertEqual(try railWidth(), expanded, accuracy: 2)
        handle.doubleTap()
        XCTAssertEqual(try railWidth(), initial, accuracy: 2)
    }

    func testWritingPreferencesAndSeparateColorsPersist() throws {
        let app = launch()
        func pick(_ code: String) {
            app.buttons["palette"].tap()
            let color = app.buttons["swatch." + code]
            XCTAssertTrue(color.waitForExistence(timeout: 6))
            if code == "E25D2E" { snap("Palette") }
            color.tap()
            XCTAssertTrue(app.buttons["Ink #" + code].waitForExistence(timeout: 5))
        }
        pick("E25D2E")
        app.buttons["tool.Highlight"].tap()
        XCTAssertFalse(app.buttons["Ink #E25D2E"].exists)
        pick("A0B7DA")
        app.buttons["tool.Pen"].tap()
        XCTAssertTrue(app.buttons["Ink #E25D2E"].exists)
        app.buttons["Pen settings"].tap()
        let slider = app.sliders.firstMatch
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        slider.adjust(toNormalizedSliderPosition: 0.65)
        let width = try XCTUnwrap(slider.value as? String)
        let toggle = app.switches["pencil-only"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        if !toggle.isHittable { app.swipeUp() }
        XCTAssertEqual(toggle.value as? String, "1")
        snap("InkSettings")
        toggle.coordinate(withNormalizedOffset: .init(dx: 0.94, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "0")
        app.buttons["Done"].tap()
        reopen(app)
        XCTAssertTrue(app.buttons["Ink #E25D2E"].exists)
        app.buttons["tool.Highlight"].tap()
        XCTAssertTrue(app.buttons["Ink #A0B7DA"].exists)
        app.buttons["tool.Pen"].tap()
        app.buttons["Pen settings"].tap()
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        XCTAssertEqual(slider.value as? String, width)
        XCTAssertEqual(toggle.value as? String, "0")
        app.buttons["Done"].tap()
        let sheet = try paper(app)
        move(sheet, from: .init(dx: 0.23, dy: 0.43), to: .init(dx: 0.59, dy: 0.59))
        XCTAssertEqual(app.buttons["undo"].value as? String, "1 strokes")
    }
}
