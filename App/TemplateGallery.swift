import SwiftUI

extension Paper {
    var color: Color {
        let v = rgba.map { Double($0) / 255 }
        return Color(.sRGB, red: v[0], green: v[1], blue: v[2], opacity: v[3])
    }
}

struct TemplateGallery: View {
    @ObservedObject var model: Workspace
    @Environment(\.dismiss) private var dismiss

    private enum Section: String, CaseIterable {
        case posters = "设计款", featured = "多张主图", classics = "经典模板"
        var hint: String {
            switch self {
            case .posters: "默认居中裁切。选好后可换画幅、关闭文字，或切换为整图。"
            case .featured: "前两三张优先放大。选好模板后，长按照片换位。"
            case .classics: "主次与画报突出第一张，胶片和相纸保留装饰框。"
            }
        }
    }
    @State private var section: Section
    init(model: Workspace) {
        self.model = model
        let mode = model.options.arrangement
        _section = State(initialValue: !mode.creative || mode.isPoster ? .posters :
                            Arrangement.featured.contains(mode) ? .featured : .classics)
    }

    private var choices: [Arrangement] {
        switch section {
        case .posters: Arrangement.posters
        case .featured: Arrangement.featured
        case .classics: [.focus, .cover, .offset, .film, .print, .grid]
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("模板分类", selection: $section) {
                        ForEach(Section.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                    Text(section.hint)
                        .font(.footnote).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ForEach(choices, id: \.self) { arrangement in
                            card(arrangement)
                        }
                    }
                }.padding(.horizontal, 18).padding(.bottom, 24)
            }
            .background(Color.canvas.ignoresSafeArea())
            .navigationTitle("创意模板").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            }
        }
    }

    @ViewBuilder private func card(_ arrangement: Arrangement) -> some View {
        let options: Options = {
            var copy = model.options
            copy.arrangement = arrangement
            return copy
        }()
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
