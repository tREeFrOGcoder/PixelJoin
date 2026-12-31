#if targetEnvironment(simulator)
import XCTest
import UIKit

@MainActor
final class CameraPreviewTests: XCTestCase {
    private func open() -> XCUIApplication {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-camera"]
        app.launch()
        let button = app.buttons["boardEditor"]
        XCTAssertTrue(button.waitForExistence(timeout: 40))
        let adaptive = app.buttons["templates"]
        let ready = NSPredicate(format: "label == '自适应' AND enabled == true")
        let wait = XCTNSPredicateExpectation(predicate: ready, object: adaptive)
        XCTAssertEqual(XCTWaiter.wait(for: [wait],timeout: 60), .completed)
        return app
    }

    private func record(_ app: XCUIApplication, _ name: String) {
        let sample = XCTAttachment(screenshot:XCUIScreen.main.screenshot())
        sample.name = name
        sample.lifetime = .keepAlways
        add(sample)
    }

    // Read the actual on-screen bitmap. Checking only the frames and the
    // percentage label misses photos painted at 1/8 scale inside a correct tile.
    private func coverage(_ element: XCUIElement, columns: Int = 3, rows: Int = 3,
                          minimum: Double = 0.86, file: StaticString = #filePath, line: UInt = #line) throws {
        let image = try XCTUnwrap(element.screenshot().image.cgImage)
        let w = columns*90, h = rows*90
        let c = try XCTUnwrap(CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                                      space:CGColorSpace(name:CGColorSpace.sRGB)!,
                                      bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
        c.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
        let bytes = c.data!.assumingMemoryBound(to:UInt8.self)
        var worst = 1.0
        for row in 0..<rows {
            for col in 0..<columns {
                var colored = 0
                for y in 4..<86 {
                    for x in 4..<86 {
                        let k = 4*((90*row+y)*w+90*col+x)
                        if min(bytes[k],bytes[k+1],bytes[k+2]) < 225 { colored += 1 }
                    }
                }
                worst = min(worst,Double(colored)/(82*82))
            }
        }
        print("Minimum screen coverage",worst)
        XCTAssertGreaterThan(worst,minimum,file:file,line:line)
    }

    func testCameraBoardGridAndAllNineChoices() throws {
        let app = open()
        record(app,"Adaptive")
        app.buttons["boardEditor"].tap()
        let canvas = app.descendants(matching:.any)["boardSurface"]
        XCTAssertTrue(canvas.waitForExistence(timeout:10))
        XCTAssertEqual(canvas.frame.width/canvas.frame.height,4.0/3,accuracy:0.01)
        record(app,"Camera")
        try coverage(canvas)
        let variants = ["等面积","错行","错列","回旋","环抱"]
        for (i,name) in variants.enumerated() {
            let choice = app.buttons["layout-\(i)"]
            XCTAssertEqual(choice.label,name)
            XCTAssertTrue(choice.isHittable)
            choice.tap()
            try coverage(canvas,columns:1,rows:1,minimum:0.78)
        }
        app.buttons["layout-0"].tap()
        canvas.coordinate(withNormalizedOffset:.init(dx:0.5,dy:0.84)).tap()
        app.buttons["tab-取景"].tap()
        record(app,"CameraCrop")
        try coverage(canvas)
        app.buttons["inspectCell"].tap()
        try coverage(canvas,columns:1,rows:1)
        app.buttons["tab-排版"].tap()
        app.buttons["tab-取景"].tap()
        XCTAssertTrue(app.buttons["inspectCell"].label.contains("放大看"))
        app.buttons["boardApply"].tap()
        let preview = app.buttons["放大预览"]
        XCTAssertTrue(preview.waitForExistence(timeout: 8))
        try coverage(preview)
        app.buttons["网格"].tap()
        record(app,"Grid")
        try coverage(preview)
        app.buttons["manyAdjust"].tap()
        XCTAssertTrue(app.buttons["gridColumnsAuto"].exists)
        try coverage(preview)
    }

    func testLongViewsStartFittedAndOnlyScrollOnRequest() throws {
        let app = open()
        let preview = app.buttons["放大预览"]
        let bounds = app.windows.firstMatch.frame
        for name in ["竖拼","横拼","网格"] {
            app.buttons[name].tap()
            XCTAssertTrue(bounds.insetBy(dx:-1,dy:-1).contains(preview.frame))
            XCTAssertLessThanOrEqual(preview.frame.maxY,app.buttons[name].frame.minY)
            if name == "横拼" { record(app,"Horizontal") }
        }
        app.buttons["templates"].tap()
        app.buttons["choice-双栏长图"].tap()
        let gallery = app.descendants(matching:.any)["galleryPreview"]
        XCTAssertTrue(gallery.waitForExistence(timeout:5))
        XCTAssertTrue(bounds.contains(gallery.frame))
        record(app,"Gallery")
        app.buttons["applyTemplate"].tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 8))
        let first = preview.frame
        XCTAssertTrue(bounds.contains(first))
        XCTAssertLessThanOrEqual(first.maxY,app.buttons["网格"].frame.minY)
        preview.tap()
        let full = app.descendants(matching:.any)["inspectorImage"]
        XCTAssertTrue(full.waitForExistence(timeout:5))
        let fitted = full.frame
        XCTAssertTrue(bounds.insetBy(dx:-1,dy:-1).contains(fitted))
        XCTAssertLessThanOrEqual(fitted.maxY,app.buttons["适宽"].frame.minY+1)
        record(app,"Inspector")
        app.buttons["适宽"].tap()
        XCTAssertGreaterThan(full.frame.height,fitted.height+30)
        app.buttons["全图"].tap()
        XCTAssertEqual(full.frame.height,fitted.height,accuracy:1)
        app.buttons["完成"].tap()
        app.buttons["templates"].tap()
        app.segmentedControls.buttons["设计款"].tap()
        app.buttons["choice-杂志封面"].tap()
        record(app,"Poster")
        try coverage(gallery,columns:1,rows:1,minimum:0.62)
        app.buttons["applyTemplate"].tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 8))
        try coverage(preview,columns:1,rows:1,minimum:0.62)
    }
}
#endif
#if targetEnvironment(simulator)
extension CameraPreviewTests {
    func testGridToolsAndLandscapeKeepImageOnScreen() throws {
        let app = open()
        app.buttons["网格"].tap()
        let preview = app.buttons["放大预览"]
        app.buttons["manyAdjust"].tap()
        XCTAssertTrue(app.buttons["gridColumnsAuto"].waitForExistence(timeout:5))
        record(app,"GridAdjust")
        XCTAssertTrue(app.windows.firstMatch.frame.contains(preview.frame))
        app.segmentedControls.buttons["整图留边"].tap()
        record(app,"GridFull")
        app.segmentedControls.buttons["等格铺满"].tap()
        app.segmentedControls.buttons["自定"].tap()
        record(app,"Custom")
        let adjust = app.buttons["manyAdjust"]
        XCTAssertLessThan(app.buttons["marginValue"].frame.maxY,adjust.frame.minY)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(preview.frame))
        XCTAssertTrue(app.buttons["manyAdjust"].isHittable)
        app.buttons["manyAdjust"].tap()
        try coverage(preview)
        XCUIDevice.shared.orientation = .landscapeLeft
        let rotated = XCTNSPredicateExpectation(predicate: NSPredicate(format:"exists == false"),
                                                object:app.buttons["manyAdjust"])
        XCTAssertEqual(XCTWaiter.wait(for:[rotated],timeout:8),.completed)
        record(app,"Landscape")
        let window = app
        XCTAssertGreaterThan(window.frame.width,window.frame.height)
        XCTAssertTrue(window.frame.contains(preview.frame))
        XCTAssertGreaterThan(preview.frame.height,100)
        app.buttons["templates"].tap()
        let gallery = app.descendants(matching:.any)["galleryPreview"]
        XCTAssertTrue(gallery.waitForExistence(timeout:5))
        record(app,"LandscapeGallery")
        XCTAssertGreaterThan(gallery.frame.height,90)
        XCTAssertTrue(window.frame.contains(gallery.frame))
        app.buttons["取消"].tap()
        app.buttons["boardEditor"].tap()
        XCTAssertTrue(app.buttons["layout-3"].waitForExistence(timeout: 6))
        app.buttons["layout-3"].tap()
        let canvas = app.descendants(matching:.any)["boardSurface"]
        record(app,"LandscapeBoard")
        XCTAssertTrue(window.frame.contains(canvas.frame))
        try coverage(canvas,columns:1,rows:1,minimum:0.73)
        app.buttons["boardCancel"].tap()
    }

    func testCameraExportIsFramedLikeOverview() throws {
        let app = open()
        app.buttons["boardEditor"].tap()
        XCTAssertTrue(app.buttons["layout-3"].waitForExistence(timeout:8))
        app.buttons["layout-3"].tap()
        record(app,"CameraSpiral")
        app.buttons["boardApply"].tap()
        let preview = app.buttons["放大预览"]
        XCTAssertTrue(preview.waitForExistence(timeout:5))
        let composition = preview.screenshot().image
        app.buttons["export"].tap()
        XCTAssertTrue(app.staticTexts["JPEG 已生成"].waitForExistence(timeout: 60))
        let rendered = app.descendants(matching:.any)["exportedImage"]
        XCTAssertTrue(rendered.waitForExistence(timeout:20))
        record(app,"Exported")
        let output = rendered.screenshot().image
        XCTAssertEqual(output.size.width/output.size.height,4.0/3,accuracy:0.02)
        func samples(_ picture: UIImage) throws -> [UInt8] {
            let c = try XCTUnwrap(CGContext(data:nil,width:48,height:36,bitsPerComponent:8,bytesPerRow:48*4,
                                          space:CGColorSpace(name:CGColorSpace.sRGB)!,
                                          bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
            c.interpolationQuality = .high
            c.draw(try XCTUnwrap(picture.cgImage),in:CGRect(x:0,y:0,width:48,height:36))
            return [UInt8](UnsafeBufferPointer(start:c.data!.assumingMemoryBound(to:UInt8.self),count:48*36*4))
        }
        let a = try samples(composition), b = try samples(output)
        let total = zip(a,b).reduce(0) { $0 + abs(Int($1.0)-Int($1.1)) }
        let error = Double(total) / Double(48*36*3)
        print("Preview versus exported JPEG, downsampled mean channel difference:", error)
        XCTAssertLessThan(error,10)
        app.buttons["完成"].tap()
    }
}
#endif
