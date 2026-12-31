import Foundation

/// Generate a little-endian 16-bit RGGB mosaic. No camera files, preview or private metadata.
enum DNGFixture {
    static func write(to url: URL) throws {
        func shorts(_ v: [Int]) -> [UInt8] { v.flatMap { [UInt8(truncatingIfNeeded: $0), UInt8(truncatingIfNeeded: $0 >> 8)] } }
        func longs(_ v: [Int]) -> [UInt8] { shorts(v.flatMap { [$0, $0 >> 16] }) }
        let w = 512, h = 384
        var tags: [Int: (Int, [UInt8])] = [:]
        for (key,value) in [256:w,257:h,258:16,259:1,262:32803,274:6,277:1,278:h,284:1,50711:1,50714:0,50778:21] {
            tags[key] = (3, shorts([value]))
        }
        tags[254] = (4, longs([0]))
        tags[271] = (2, Array("PixelJoin\0".utf8))
        tags[272] = (2, Array("Test\0".utf8))
        tags[273] = (4, longs([0]))
        tags[279] = (4, longs([2*w*h]))
        tags[33421] = (3, shorts([2,2]))
        tags[33422] = (1, [0,1,1,2])
        tags[50706] = (1, [1,4,0,0])
        tags[50707] = (1, [1,1,0,0])
        tags[50708] = (2, Array("PixelJoin Test\0".utf8))
        tags[50710] = (1, [0,1,2])
        tags[50717] = (4, longs([65535]))
        tags[50719] = (4, longs([4,4]))
        tags[50720] = (4, longs([w-8,h-8]))
        tags[50829] = (4, longs([0,0,h,w]))
        let matrix = [32405,-15371,-4985,-9693,18760,415,556,-2040,10572]
        tags[50721] = (10, longs(matrix.flatMap { [$0,10000] }))
        tags[50728] = (5, longs([1,1,1,1,1,1]))
        let start = 8 + 2 + 12 * tags.count + 4
        let dataStart = tags.values.reduce(start) { $0 + ($1.1.count > 4 ? ($1.1.count+1)/2*2 : 0) }
        tags[273] = (4, longs([dataStart]))
        var table = shorts([0x4949,42,8,0,tags.count]), extra = [UInt8]()
        for key in tags.keys.sorted() {
            let (type,data) = tags[key]!
            table += shorts([key,type])
            table += longs([data.count / [0,1,1,2,4,8,1,1,2,4,8][type]])
            if data.count > 4 {
                table += longs([start+extra.count])
                extra += data
                if extra.count % 2 != 0 { extra.append(0) }
            } else { table += data + Array(repeating: 0, count: 4-data.count) }
        }
        var file = Data(table + longs([0]) + extra)
        for y in 0..<h {
            for x in 0..<w {
                let channel = (y%2)*2 + x%2
                let sample = [x*90,y*150,y*150,26000][channel]
                file.append(contentsOf: shorts([sample]))
            }
        }
        try file.write(to: url)
    }
}
