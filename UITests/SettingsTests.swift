#if targetEnvironment(simulator)
import XCTest

@MainActor
final class SettingsTests: XCTestCase {
    func testCompactExportSurvivesRelaunch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let gear = app.buttons["settings"]
        XCTAssertTrue(gear.waitForExistence(timeout: 10))
        gear.tap()
        let small = app.segmentedControls.buttons["小文件"]
        XCTAssertTrue(small.waitForExistence(timeout: 4))
        small.tap()
        app.buttons["applySettings"].tap()
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["sample"].waitForExistence(timeout: 12))
        app.buttons["sample"].tap()
        let button = app.buttons["export"]
        XCTAssertTrue(button.waitForExistence(timeout: 12))
        if !button.isHittable { app.swipeUp() }
        button.tap()
        XCTAssertTrue(app.staticTexts["JPEG 已生成"].waitForExistence(timeout: 16))
        app.buttons["完成"].tap()
        gear.tap()
        XCTAssertTrue(app.segmentedControls.buttons["原质"].waitForExistence(timeout: 5))
        app.segmentedControls.buttons["原质"].tap()
        app.buttons["applySettings"].tap()
    }
}
#endif
