import SwiftUI

struct SpacingControls: View {
    @Binding var options: Options

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                row("内间距", outside: false)
                row("外边距", outside: true)
            }
            Button { options.linkSpacing() } label: {
                VStack(spacing: 4) {
                    Image(systemName: options.linked ? "link" : "link.badge.plus")
                        .font(.system(size: 17, weight: .semibold))
                    Text(options.linked ? "等距" : "独立").font(.caption2.weight(.semibold))
                }
                .frame(width: 44, height: 58)
                .background(Color.pine.opacity(options.linked ? 0.15 : 0.055), in: .rect(cornerRadius: 12))
            }.accessibilityIdentifier("linkSpacing")
            .accessibilityLabel(options.linked ? "解除内外等距" : "让外边距等于内间距")
        }
    }

    private func row(_ label: String, outside: Bool) -> some View {
        let value = outside ? options.margin : options.spacing
        return HStack(spacing: 9) {
            Text(label).font(.subheadline).fixedSize()
            Slider(value: Binding(get: { Double(value) },
                                  set: { options.setSpacing(Int($0.rounded()), outside: outside) }),
                   in: 0...256, step: 1)
                .accessibilityLabel(label)
                .accessibilityValue("\(value) 像素")
            Menu {
                ForEach([0, 1, 2, 4, 8, 12, 16, 24, 32, 48, 64, 96, 128, 192, 256], id: \.self) { number in
                    Button("\(number) px") { options.setSpacing(number, outside: outside) }
                }
            } label: {
                Text("\(value) px").font(.subheadline.monospacedDigit())
                    .frame(minWidth: 55, minHeight: 36, alignment: .trailing)
            }.accessibilityIdentifier(outside ? "marginValue" : "gapValue")
        }
    }
}

struct PosterControls: View {
    @Binding var options: Options

    var body: some View {
        Picker("画幅", selection: Binding(get: { options.ratio ?? .portrait }, set: { options.ratio = $0 })) {
            ForEach(PosterRatio.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }.pickerStyle(.segmented)
        HStack(spacing: 14) {
            Picker("取景", selection: Binding(get: { options.wholePhotos ?? false }, set: { options.wholePhotos = $0 })) {
                Text("铺满裁切").tag(false)
                Text("整图").tag(true)
            }.pickerStyle(.segmented)
            Button { options.lettering = !(options.lettering ?? true) } label: {
                Label("文字", systemImage: options.lettering == false ? "circle" : "checkmark.circle.fill")
            }.fixedSize().accessibilityValue(options.lettering == false ? "关闭" : "开启")
            Menu {
                ForEach([0,4,8,16,24,32,48,64,96,128,192,256], id: \.self) { px in
                    Button("\(px) px") {
                        if options.linked { options.linkSpacing() }
                        options.setSpacing(px, outside: true)
                    }
                }
            } label: {
                Text("外框 \(options.margin) px").font(.caption.monospacedDigit())
            }.fixedSize()
        }
    }
}
