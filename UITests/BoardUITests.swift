#if targetEnvironment(simulator)
import XCTest

@MainActor
final class BoardUITests: XCTestCase {
    private func open() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-nine"]
        app.launch()
        XCTAssertTrue(app.staticTexts["1378 × 1828 px"].waitForExistence(timeout: 20))
        app.buttons["boardEditor"].tap()
        XCTAssertTrue(app.buttons["ratio-16:9"].waitForExistence(timeout: 7))
        return app
    }

    private func surface(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["boardSurface"]
    }

    private func remember(_ app: XCUIApplication, _ label: String) {
        let photo = XCTAttachment(screenshot: app.screenshot())
        photo.name = label
        photo.lifetime = .keepAlways
        add(photo)
    }

    func testRatioOptionsCropUndoCancelAndExport() {
        let app = open()
        remember(app,"Ideas")
        app.buttons["layout-1"].tap()
        remember(app,"Soft")
        app.buttons["ratio-16:9"].tap()
        let surface = surface(app)
        XCTAssertEqual(surface.frame.width/surface.frame.height, 16.0/9.0, accuracy: 0.025)
        remember(app,"Wide")
        XCTAssertEqual(app.buttons["layout-5"].label,"少裁")
        XCTAssertTrue(app.buttons["layout-5"].isHittable)
        app.buttons["layout-5"].tap()
        app.buttons["layout-1"].tap()
        app.buttons["boardCancel"].tap()
        XCTAssertTrue(app.staticTexts["1378 × 1828 px"].waitForExistence(timeout: 6))
        app.buttons["boardEditor"].tap()
        app.buttons["keepCells"].tap()
        app.buttons["ratio-16:9"].tap()
        app.buttons["keepCells"].tap()
        app.buttons["ratio-4:3"].tap()
        remember(app,"Layout")
        app.buttons["tab-取景"].tap()
        let stats = app.staticTexts["boardStats"]
        let before = stats.label
        app.buttons["turnPhoto"].tap()
        let rotated = stats.label
        XCTAssertNotEqual(rotated,before)
        app.buttons["boardUndo"].tap()
        XCTAssertEqual(before,stats.label)
        app.buttons["boardRedo"].tap()
        XCTAssertEqual(rotated,stats.label)
        app.buttons["fitPhoto"].tap()
        XCTAssertTrue(stats.label.contains("100%"))
        app.buttons["resetPhoto"].tap()
        app.sliders["框内放大"].adjust(toNormalizedSliderPosition: 0.45)
        XCTAssertNotEqual(before,stats.label)
        remember(app, "Crop")
        let zoomed = stats.label.replacingOccurrences(of:" ",with:"")
        app.buttons["inspectCell"].tap()
        XCTAssertEqual(stats.label.replacingOccurrences(of:" ",with:""),zoomed)
        app.buttons["下一张"].tap()
        XCTAssertTrue(stats.label.contains("2/9"))
        app.buttons["上一张"].tap()
        XCTAssertEqual(stats.label.replacingOccurrences(of:" ",with:""),zoomed)
        app.buttons["inspectCell"].tap()
        app.buttons["tab-间距"].tap()
        app.segmentedControls.buttons["中"].tap()
        remember(app, "Space")
        app.buttons["boardApply"].tap()
        XCTAssertTrue(app.buttons["export"].waitForExistence(timeout: 5))
        let preview = app.buttons["放大预览"]
        XCTAssertEqual(preview.frame.width/preview.frame.height, 4.0/3.0, accuracy: 0.02)
        app.buttons["export"].tap()
        XCTAssertTrue(app.staticTexts["PNG 已生成"].waitForExistence(timeout: 20))
        app.buttons["完成"].tap()
        app.buttons["boardEditor"].tap()
        XCTAssertTrue(app.buttons["boardApply"].waitForExistence(timeout: 5))
        XCTAssertEqual(surface.frame.width/surface.frame.height, 4.0/3.0, accuracy: 0.025)
        app.buttons["tab-间距"].tap()
        XCTAssertTrue(app.segmentedControls.buttons["中"].isSelected)
    }

    func testRealDividerDragZoomAndSwap() {
        let app = open()
        let canvas = surface(app)
        func point(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
            canvas.coordinate(withNormalizedOffset: CGVector(dx:x,dy:y))
        }
        point(0.50,0.5).tap()
        let stats = app.staticTexts["boardStats"]
        XCTAssertTrue(stats.waitForExistence(timeout: 5))
        XCTAssertTrue(stats.label.contains("11%"))
        point(0.666,0.5).press(forDuration: 0.06, thenDragTo: point(0.78,0.5))
        XCTAssertTrue(stats.label.contains("占比"))
        XCTAssertFalse(stats.label.contains("11%"))
        let moved = stats.label
        remember(app,"Divider")
        app.buttons["boardUndo"].tap()
        XCTAssertTrue(stats.label.contains("11%"))
        app.buttons["boardRedo"].tap()
        XCTAssertEqual(stats.label,moved)
        app.buttons["equalize"].tap()
        // A deliberate pause on a handle must not turn the drag into a swap.
        point(0.666,0.5).press(forDuration: 0.52, thenDragTo: point(0.78,0.5))
        XCTAssertEqual(stats.label, moved)
        app.buttons["equalize"].tap()
        app.segmentedControls.buttons["整线"].tap()
        app.buttons["growCell"].tap()
        XCTAssertFalse(stats.label.contains("11%"))
        app.buttons["equalize"].tap()
        canvas.pinch(withScale: 2.2, velocity: 1.5)
        XCTAssertTrue(stats.label.contains("可见"))
        XCTAssertFalse(stats.label.contains("100%"))
        let zoom = stats.label.components(separatedBy: "可见 ").last!
        point(0.5,0.5).press(forDuration:0.55,thenDragTo:point(0.16,0.16))
        XCTAssertTrue(stats.label.contains("1/9"))
        XCTAssertTrue(stats.label.hasSuffix(zoom))
        app.buttons["boardApply"].tap()
    }
}
#endif
