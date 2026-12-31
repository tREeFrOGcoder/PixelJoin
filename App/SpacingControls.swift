import SwiftUI

struct SpacingControls: View {
    @Binding var options: Options

    var plan: CanvasPlan?

    var body: some View {
        VStack(spacing: 5) {
            Picker("间距", selection: Binding(get: { options.gapStyle }, set: { style in
                if let style {
                    options.gapStyle = style
                    options.linked = true
                } else {
                    options.gap = min(256, plan?.gap ?? options.gapStyle?.pixels(for: Pixels(width: 2000, height: 2000)) ?? 0)
                    options.outer = min(256, plan?.margin ?? options.gap)
                    options.gapStyle = nil
                }
            })) {
                ForEach(GapStyle.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                Text("自定").tag(GapStyle?.none)
            }.pickerStyle(.segmented).accessibilityIdentifier("spacingPresets")
            if let style = options.gapStyle {
                HStack {
                    Text("短边 \(style.percent)%").monospacedDigit()
                    if let plan { Text("· \(plan.gap) px").monospacedDigit() }
                    Spacer()
                    Button {
                        options.linked.toggle()
                        options.outer = 0
                    } label: {
                        Label(options.linked ? "外框等宽" : (options.outer == 0 ? "无外框" : "外框 \(options.outer) px"),
                              systemImage: options.linked ? "checkmark.square.fill" : "square")
                    }.buttonStyle(.borderless).foregroundStyle(Color.pine)
                }.font(.caption.weight(.medium)).foregroundStyle(.secondary).frame(minHeight: 34)
            } else {
                advanced
            }
        }
    }

    private var advanced: some View {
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

    var many = false
    var margin: Int?

    var body: some View {
        if many {
            HStack {
                Text("构图").font(.subheadline)
                Picker("构图", selection: $options.composition) {
                    Text("默认").tag(PhotoComposition?.none)
                    ForEach(PhotoComposition.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                }.pickerStyle(.segmented)
            }
            HStack {
                Text("画幅").font(.subheadline)
                if options.composition == .double {
                    Spacer()
                    Text("双栏自动延长画幅").font(.footnote).foregroundStyle(.secondary).frame(height: 32)
                } else {
                    Picker("画幅", selection: $options.ratio) {
                        Text("自动").tag(PosterRatio?.none)
                        ForEach(PosterRatio.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                    }.pickerStyle(.segmented)
                }
            }
            HStack {
                Text("取景").font(.subheadline)
                Picker("取景", selection: $options.wholePhotos) {
                    Text("轻裁").tag(Bool?.none)
                    Text("整图").tag(Optional(true))
                    Text("铺满裁切").tag(Optional(false))
                }.pickerStyle(.segmented)
            }
        } else {
            Picker("画幅", selection: Binding(get: { options.ratio ?? .portrait }, set: { options.ratio = $0 })) {
                ForEach(PosterRatio.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
        }
        HStack(spacing: 14) {
            if many {
                Text("装帧").foregroundStyle(.secondary)
                Spacer()
            } else {
                Picker("取景", selection: Binding(get: { options.wholePhotos ?? false }, set: { options.wholePhotos = $0 })) {
                    Text("铺满裁切").tag(false)
                    Text("整图").tag(true)
                }.pickerStyle(.segmented)
            }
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
                Group {
                    if let style = options.gapStyle, options.linked, margin == nil {
                        Text("外框 · \(style.rawValue)")
                    } else {
                        Text("外框 \(margin ?? options.margin) px")
                    }
                }.font(.caption.monospacedDigit())
            }.fixedSize()
        }
    }
}
