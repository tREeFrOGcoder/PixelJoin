import SwiftUI

/// Show the full width on tall pages. A narrow overview is still available in the inspector.
struct PhotoViewport<Content: View>: View {
    let size: Pixels
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            let ratio = CGFloat(size.height)/CGFloat(size.width)
            if w*ratio > h*1.16 {
                ScrollView(.vertical) {
                    content().frame(width: w, height: min(w*ratio, 5400))
                }.scrollIndicatorsFlash(onAppear: true)
            } else if h/ratio > w*1.65 {
                ScrollView(.horizontal) {
                    content().frame(width: min(h/ratio, 5400), height: h)
                }.scrollIndicatorsFlash(onAppear: true)
            } else {
                content().frame(width: w, height: h)
            }
        }
        .id(size.label)
    }
}
