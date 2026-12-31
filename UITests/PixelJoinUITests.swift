#if targetEnvironment(simulator)
import XCTest

final class PixelJoinUITests: XCTestCase {
    @MainActor
    func testSampleExport() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["sample"].waitForExistence(timeout: 15))
        app.buttons["sample"].tap()
        let button = app.buttons["export"]
        XCTAssertTrue(button.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["1616 × 1216 px"].waitForExistence(timeout: 8))
        app.buttons["横拼"].tap()
        XCTAssertTrue(app.staticTexts["3248 × 600 px"].waitForExistence(timeout: 3))
        app.buttons["竖拼"].tap()
        XCTAssertTrue(app.staticTexts["800 × 2448 px"].waitForExistence(timeout: 3))
        app.buttons["网格"].tap()
        app.buttons["templates"].tap()
        XCTAssertTrue(app.buttons["choice-杂志封面"].waitForExistence(timeout: 5))
        app.segmentedControls.buttons["多张主图"].tap()
        let wings = app.buttons["choice-双翼"]
        XCTAssertTrue(wings.waitForExistence(timeout: 5))
        wings.tap()
        XCTAssertTrue(app.staticTexts["创意模板"].waitForExistence(timeout: 4))
        app.buttons["templates"].tap()
        app.segmentedControls.buttons["经典模板"].tap()
        let film = app.buttons["choice-胶片"]
        XCTAssertTrue(film.waitForExistence(timeout: 5))
        film.tap()
        XCTAssertTrue(app.staticTexts["间距按装饰框边缘计算"].waitForExistence(timeout: 4))
        if !button.isHittable { app.swipeUp() }
        button.tap()
        XCTAssertTrue(app.staticTexts["PNG 已生成"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["保存到相册"].exists)
        XCTAssertTrue(app.buttons["存到文件"].exists)
        app.buttons["完成"].tap()
        XCTAssertTrue(button.waitForExistence(timeout: 4))
    }
}
#endif
