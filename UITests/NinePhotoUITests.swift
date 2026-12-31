#if targetEnvironment(simulator)
import XCTest

@MainActor
final class NinePhotoUITests: XCTestCase {
    func testNinePhotosPreviewCancelApplyAdjustAndExport() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-nine"]
        app.launch()
        XCTAssertTrue(app.staticTexts["1378 × 1828 px"].waitForExistence(timeout: 18))
        let templates = app.buttons["templates"]
        templates.tap()
        XCTAssertTrue(app.buttons["choice-双栏长图"].waitForExistence(timeout: 6))
        app.buttons["choice-双栏长图"].tap()
        app.buttons["取消"].tap()
        XCTAssertTrue(app.staticTexts["1378 × 1828 px"].waitForExistence(timeout: 6))
        templates.tap()
        app.segmentedControls.buttons["设计款"].tap()
        app.buttons["choice-蓝调手账"].tap()
        app.buttons["applyTemplate"].tap()
        let adjust = app.buttons["manyAdjust"]
        XCTAssertTrue(adjust.waitForExistence(timeout: 5))
        adjust.tap()
        app.segmentedControls.buttons["1:1"].tap()
        app.segmentedControls.buttons["双栏"].tap()
        XCTAssertTrue(app.staticTexts["双栏自动延长画幅"].waitForExistence(timeout: 4))
        app.segmentedControls.buttons["整图"].tap()
        adjust.tap()
        let canvas = app.buttons["放大预览"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        let before = canvas.frame.minY
        app.swipeUp()
        XCTAssertEqual(canvas.frame.minY, before, accuracy: 1)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(canvas.frame))
        XCTAssertLessThanOrEqual(canvas.frame.maxY,app.buttons["网格"].frame.minY)
        app.buttons["export"].tap()
        XCTAssertTrue(app.staticTexts["PNG 已生成"].waitForExistence(timeout: 17))
        app.buttons["完成"].tap()
    }
}
#endif
