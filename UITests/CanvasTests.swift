#if targetEnvironment(simulator)
import XCTest
import UIKit

@MainActor
final class CanvasTests: XCTestCase {
    private func openSample() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["sample"].waitForExistence(timeout: 15))
        app.buttons["sample"].tap()
        XCTAssertTrue(app.staticTexts["1618 × 1218 px"].waitForExistence(timeout: 12))
        return app
    }

    func testInnerAndOuterCanBeLinkedAndEditedSeparately() {
        let app = openSample()
        app.segmentedControls.buttons["自定"].tap()
        app.buttons["linkSpacing"].tap()
        app.buttons["gapValue"].tap()
        app.buttons["16 px"].tap()
        let edge = app.buttons["marginValue"]
        XCTAssertTrue(edge.waitForExistence(timeout: 3))
        edge.tap()
        app.buttons["24 px"].tap()
        XCTAssertTrue(app.staticTexts["1664 × 1264 px"].waitForExistence(timeout: 4))
        app.buttons["linkSpacing"].tap()
        XCTAssertTrue(app.staticTexts["1648 × 1248 px"].waitForExistence(timeout: 4))
        app.buttons["gapValue"].tap()
        app.buttons["0 px"].tap()
        XCTAssertTrue(app.staticTexts["1600 × 1200 px"].waitForExistence(timeout: 4))
    }

    // Compare the actual rendered sample colors on either side of the gesture.
    private func sample(_ canvas: XCUIElement, at point: CGVector) throws -> [Int] {
        let image = try XCTUnwrap(canvas.screenshot().image.cgImage)
        let area = CGRect(x: CGFloat(image.width) * point.dx - 4, y: CGFloat(image.height) * point.dy - 4,
                          width: 8, height: 8)
        let patch = try XCTUnwrap(image.cropping(to: area))
        let ctx = try XCTUnwrap(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8,
                                         bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(patch, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let data = ctx.data!.assumingMemoryBound(to: UInt8.self)
        return [Int(data[0]), Int(data[1]), Int(data[2])]
    }

    func testNinePhotoCanvasSwapsAcrossFirstRow() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-nine"]
        app.launch()
        XCTAssertTrue(app.staticTexts["1378 × 1828 px"].waitForExistence(timeout: 15))
        let canvas = app.buttons["放大预览"]
        let left = CGVector(dx: 1.0/6, dy: 1.0/6), center = CGVector(dx: 0.5, dy: 1.0/6)
        let beforeLeft = try sample(canvas, at: left), beforeCenter = try sample(canvas, at: center)
        XCTAssertNotEqual(beforeLeft, beforeCenter)
        canvas.coordinate(withNormalizedOffset: left).press(forDuration: 0.45,
                                                            thenDragTo: canvas.coordinate(withNormalizedOffset: center))
        let afterLeft = try sample(canvas, at: left), afterCenter = try sample(canvas, at: center)
        for channel in 0..<3 {
            XCTAssertEqual(afterLeft[channel], beforeCenter[channel], accuracy: 6)
            XCTAssertEqual(afterCenter[channel], beforeLeft[channel], accuracy: 6)
        }
    }

    func testPressAndDragSwapsTheTwoPhotosOnCanvas() throws {
        let app = openSample()
        let canvas = app.buttons["放大预览"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        // The artwork has gradients. Sample the SAME local pixel in the two 800 x 600 tiles,
        // after accounting for the 6 px gutter and letterboxing in the view.
        let size = canvas.frame.size
        let factor = min(size.width / 1618, size.height / 1218)
        let a = CGVector(dx: 0.5 - 563 * factor / size.width, dy: 0.5 - 403 * factor / size.height)
        let b = CGVector(dx: 0.5 + 243 * factor / size.width, dy: 0.5 + 203 * factor / size.height)
        let first = try sample(canvas, at: a), last = try sample(canvas, at: b)
        XCTAssertNotEqual(first, last)
        canvas.coordinate(withNormalizedOffset: a).press(forDuration: 0.45,
                                                         thenDragTo: canvas.coordinate(withNormalizedOffset: b))
        let afterA = try sample(canvas, at: a), afterB = try sample(canvas, at: b)
        for channel in 0..<3 {
            XCTAssertEqual(afterA[channel], last[channel], accuracy: 6)
            XCTAssertEqual(afterB[channel], first[channel], accuracy: 6)
        }
    }
}
#endif
