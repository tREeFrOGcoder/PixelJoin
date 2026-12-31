#if targetEnvironment(simulator)
import XCTest

@MainActor
final class DesignTests: XCTestCase {
    func testPosterVariantAndDetailComparison() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-demo","-templates"]
        app.launch()
        let choice = app.buttons["choice-蓝调手账"]
        XCTAssertTrue(choice.waitForExistence(timeout: 18))
        choice.tap()
        let square = app.segmentedControls.buttons["1:1"]
        XCTAssertTrue(square.waitForExistence(timeout: 8))
        square.tap()
        app.segmentedControls.buttons["整图"].tap()
        app.buttons["文字"].tap()
        let export = app.buttons["export"]
        if !export.isHittable { app.swipeUp() }
        export.tap()
        XCTAssertTrue(app.staticTexts["PNG 已生成"].waitForExistence(timeout: 20))
        let zoom = app.segmentedControls.buttons["100%"]
        XCTAssertTrue(zoom.waitForExistence(timeout: 5))
        zoom.tap()
        XCTAssertTrue(app.descendants(matching: .any)["pixelDetail"].waitForExistence(timeout: 8))
        app.buttons["variant-JPEG"].tap()
        XCTAssertTrue(app.staticTexts["JPEG 已生成"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.descendants(matching: .any)["pixelDetail"].waitForExistence(timeout: 8))
        app.buttons["variant-PNG"].tap()
        XCTAssertTrue(app.staticTexts["PNG 已生成"].waitForExistence(timeout: 4))
        app.buttons["variant-HEIC"].tap()
        XCTAssertTrue(app.staticTexts["HEIC 已生成"].waitForExistence(timeout: 25))
        XCTAssertTrue(app.descendants(matching: .any)["pixelDetail"].waitForExistence(timeout: 8))
        app.buttons["完成"].tap()
        XCTAssertTrue(export.waitForExistence(timeout: 5))
    }
}
#endif
