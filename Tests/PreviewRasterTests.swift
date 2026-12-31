import CoreGraphics
import XCTest
@testable import JoinCore

final class PreviewRasterTests: XCTestCase {
    private func bitmap(_ width: Int, _ height: Int) throws -> CGContext {
        try XCTUnwrap(CGContext(data:nil, width:width, height:height, bitsPerComponent:8,
                                bytesPerRow:width*4, space:CGColorSpace(name:CGColorSpace.sRGB)!,
                                bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
    }

    private func quadrants(_ width: Int, _ height: Int) throws -> CGImage {
        let c = try bitmap(width,height)
        for i in 0...3 {
            c.setFillColor(red:CGFloat(i+1)/5,green:0.25,blue:0.6,alpha:1)
            c.fill(CGRect(x:i%2*width/2,y:i/2*height/2,width:width/2,height:height/2))
        }
        return try XCTUnwrap(c.makeImage())
    }

    func testOrientedThumbnailMatchesOriginalThroughCropRotationAndZoom() throws {
        let logical = Pixels(width: 4096, height: 3072)
        let original = try quadrants(logical.width,logical.height)
        let preview = PreviewRaster(image:try quadrants(768,576), size:logical)
        let frame = CGSize(width:272,height:204)
        for turns in 0..<4 {
            for zoom in [1.0,1.35,2.1] {
                let crop = Framing(turns:turns,zoom:zoom,x:0.35,y:0.76)
                let ref = try bitmap(272,204), actual = try bitmap(272,204)
                crop.paint(original,size:logical,transform:.identity,in:frame,context:ref)
                preview.paint(crop,in:frame,context:actual)
                let a = actual.data!.assumingMemoryBound(to:UInt8.self)
                let b = ref.data!.assumingMemoryBound(to:UInt8.self)
                var missing = 0, wrong = 0
                for i in stride(from:0,to:272*204*4,by:4) {
                    if a[i+3] < 250 { missing += 1 }
                    if abs(Int(a[i])-Int(b[i])) > 12 { wrong += 1 }
                }
                XCTAssertEqual(missing,0)
                XCTAssertLessThan(wrong,272+204,"Only interpolated edges can differ.")
            }
        }
    }

    func testRoundedThumbnailMapsEntireUprightExtent() throws {
        let raster = PreviewRaster(image:try quadrants(768,510),size:Pixels(width:6048,height:4016))
        let extent = CGRect(x:0,y:0,width:768,height:510).applying(raster.transform)
        XCTAssertEqual(extent.width,6048,accuracy:0.0001)
        XCTAssertEqual(extent.height,4016,accuracy:0.0001)
    }

    func testEveryDesignDrawsLargeSourceThumbnailsAtFullSlotSize() throws {
        let sizes = Array(repeating: Pixels(width:6144,height:4608), count:9)
        let image = try quadrants(768,576)
        let raster = PreviewRaster(image:image,size:sizes[0])
        for kind in Arrangement.posters {
            let plan = try CanvasPlan(sizes,Options(arrangement:kind,encoding:.init(preset:.compact)))
            let poster = try XCTUnwrap(plan.poster)
            let w = 450, h = w*plan.size.height/plan.size.width
            let c = try bitmap(w,h)
            c.translateBy(x:0,y:CGFloat(h))
            c.scaleBy(x:CGFloat(w)/CGFloat(plan.size.width),y:-CGFloat(h)/CGFloat(plan.size.height))
            poster.paint(in:c,size:plan.size) { _ in (raster.image,raster.size,raster.transform) }
            let bytes = c.data!.assumingMemoryBound(to:UInt8.self)
            var fromPhoto = 0
            for n in stride(from:0,to:w*h*4,by:4) {
                if abs(Int(bytes[n+1])-64) <= 2 && abs(Int(bytes[n+2])-153) <= 2 { fromPhoto += 1 }
            }
            XCTAssertGreaterThan(Double(fromPhoto)/Double(w*h),0.70,kind.rawValue)
        }
    }

    func testManualMarginDoesNotSlowDividerDrag() throws {
        let sizes = Array(repeating:Pixels(width:600,height:800),count:9)
        let options = Options(arrangement:.canvas,gap:60,linked:false,outer:170)
        let plan = try CanvasPlan(sizes,options)
        let fit = CanvasFit(plan:plan,viewport:.init(width:450,height:660))
        var board = Board(sizes:sizes,ratio:.portrait)
        board.move(.init(index:0,edge:.right),by:20/fit.partitionSize.width,together:false,snap:0)
        var changed = options
        changed.board = board
        let next = try CanvasPlan(sizes,changed)
        XCTAssertEqual(CGFloat(next.tiles[0].size.width-plan.tiles[0].size.width)*fit.factor,20,accuracy:0.5)
    }
}
