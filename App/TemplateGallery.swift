import SwiftUI

extension Paper {
    var color: Color {
        let v = rgba.map { Double($0) / 255 }
        return Color(.sRGB, red: v[0], green: v[1], blue: v[2], opacity: v[3])
    }
}

struct TemplateGallery: View {
    @ObservedObject var model: Workspace
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dismiss) private var dismiss

    private enum Section: String, CaseIterable {
        case adaptive = "大图", posters = "设计款", featured = "多张主图", classics = "经典模板"
        var hint: String {
            switch self {
            case .adaptive: "保留完整照片。先选自适应，再试试大主图或双栏长图。"
            case .posters: "默认居中裁切。选好后可换画幅、关闭文字，或切换为整图。"
            case .featured: "前两三张优先放大。选好模板后，长按照片换位。"
            case .classics: "主次与画报突出第一张，胶片和相纸保留装饰框。"
            }
        }
    }
    @State private var section: Section
    @State private var selected: Arrangement
    private var many: Bool { model.photos.count >= 6 }
    init(model: Workspace) {
        self.model = model
        let mode = model.options.arrangement
        let start: Arrangement = mode.creative && mode != .canvas ? mode : model.photos.count >= 6 ? .smart : .editorial
        _selected = State(initialValue: start)
        _section = State(initialValue: Arrangement.adaptive.contains(start) ? .adaptive :
                         start.isPoster ? .posters : Arrangement.featured.contains(start) ? .featured : .classics)
    }

    private var choices: [Arrangement] {
        switch section {
        case .adaptive: Arrangement.adaptive
        case .posters: Arrangement.posters
        case .featured: Arrangement.featured
        case .classics: [.focus, .cover, .offset, .film, .print, .grid]
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("模板分类", selection: $section) {
                    ForEach(Section.allCases, id: \.self) { item in
                        Text(item.rawValue).tag(item)
                    }
                }.pickerStyle(.segmented)
                if many {
                    largePreview
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(section.hint).font(.footnote).foregroundStyle(.secondary)
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                                ForEach(choices, id: \.self) { card($0) }
                            }
                        }.padding(.bottom, 24)
                    }
                }
            }.padding(.horizontal, many ? 14 : 18)
            .onChange(of: section) { _, _ in
                let active = model.options.arrangement
                selected = choices.contains(active) ? active : choices[0]
            }
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle("创意模板").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                if many {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("应用") {
                            model.options.arrangement = selected
                            dismiss()
                        }.accessibilityIdentifier("applyTemplate")
                    }
                }
            }
        }
    }

    private func settings(_ mode: Arrangement) -> Options {
        var copy = model.options
        copy.arrangement = mode
        return copy
    }

    private var hint: String {
        switch selected {
        case .smart: "保留全图，按照片比例自动排布"
        case .leadPhoto: "放大第一张，其余照片完整入图"
        case .doubleColumn: "完整显示双栏，应用后可放大查看"
        case .grid: model.options.sizing == .original || model.options.gridWhole == true
            ? "保留完整照片，比例不同时可能留边" : "等格铺满，比例不同时会裁边"
        default: selected.isPoster ? "应用后点「调整」可换构图和取景" : "保留全图，长按照片可换位"
        }
    }

    @ViewBuilder private var largePreview: some View {
        let options = settings(selected)
        if let layout = try? CanvasPlan(model.photos.map(\.source.size), options) {
            if verticalSizeClass == .compact {
                GeometryReader { proxy in
                    HStack(spacing: 12) {
                        overview(layout, options)
                        ScrollView { choiceStrip }
                            .frame(width: min(proxy.size.width*0.49, 385))
                    }
                }
            } else {
                overview(layout, options)
                choiceStrip
            }
        }
    }

    private func overview(_ layout: CanvasPlan, _ options: Options) -> some View {
        PhotoViewport(size: layout.size) {
            Composition(photos: model.photos, plan: layout, paper: options.background)
                .accessibilityElement().accessibilityLabel("模板大图预览")
                .accessibilityIdentifier("galleryPreview")
        }
        .clipped()
        .id(selected)
    }

    private var choiceStrip: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                Text(selected.rawValue).font(.headline)
                Spacer()
                Text(hint).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 9) {
                    ForEach(choices, id: \.self) { item in
                        let settings = settings(item)
                        if let choice = try? CanvasPlan(model.photos.map(\.source.size), settings) {
                            Button { selected = item } label: {
                                VStack(spacing: 6) {
                                    Composition(photos: model.photos, plan: choice, paper: settings.background)
                                        .frame(width: 76, height: 81)
                                        .padding(5)
                                        .background(.quinary, in: .rect(cornerRadius: 9))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 9)
                                                .strokeBorder(selected == item ? Color.pine : .clear, lineWidth: 3)
                                        }
                                    Text(item.rawValue).font(.caption.weight(.semibold))
                                        .foregroundStyle(selected == item ? Color.pine : .secondary)
                                }
                            }.buttonStyle(.plain).accessibilityIdentifier("choice-\(item.rawValue)")
                        }
                    }
                }.padding(.vertical, 3)
            }.scrollIndicators(.hidden).id(section).padding(.bottom, 12)
        }
    }

    @ViewBuilder private func card(_ arrangement: Arrangement) -> some View {
        let options = settings(arrangement)
        let current = model.options.arrangement == arrangement
        if let layout = try? CanvasPlan(model.photos.map(\.source.size), options) {
            Button {
                model.options.arrangement = arrangement
                dismiss()
            } label: {
                VStack(spacing: 10) {
                    Composition(photos: model.photos, plan: layout, paper: options.background)
                        .aspectRatio(arrangement.isPoster ? 0.80 : 1.20, contentMode: .fit).padding(arrangement.isPoster ? 1 : 6)
                    HStack {
                        Text(arrangement.rawValue).font(.subheadline.weight(.semibold))
                        Spacer()
                        Image(systemName: current ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(current ? Color.pine : Color.secondary.opacity(0.45))
                    }.padding(.horizontal, 6)
                }
                .padding(10).background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 18))
                .overlay {
                    if current { RoundedRectangle(cornerRadius: 18).stroke(Color.pine, lineWidth: 2) }
                }
            }.buttonStyle(.plain).accessibilityIdentifier("choice-\(arrangement.rawValue)")
        }
    }
}
