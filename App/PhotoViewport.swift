import SwiftUI

/// An overview always fits both axes. Keep the hit area on the visible
/// collage, even for a very tall strip or a wide landscape composition.
struct PhotoViewport<Content: View>: View {
    let size: Pixels
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { proxy in
            let w = CGFloat(size.width), h = CGFloat(size.height)
            let scale = min(proxy.size.width / w, proxy.size.height / h)
            content()
                .frame(width: w * scale, height: h * scale)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
    }
}
