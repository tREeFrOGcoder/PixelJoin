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

    @State private var showFeatured: Bool
    init(model: Workspace) {
        self.model = model
        let mode = model.options.arrangement
        _showFeatured = State(initialValue: !mode.creative || Arrangement.featured.contains(mode))
    }

    private var choices: [Arrangement] {
        showFeatured ? Arrangement.featured : [.focus, .cover, .offset, .film, .print, .grid]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("模板分类", selection: $showFeatured) {
                        Text("多张主图").tag(true)
                        Text("经典模板").tag(false)
                    }.pickerStyle(.segmented)
                    Text(showFeatured ? "前两三张优先放大。选好模板后，长按照片换位。"
                                      : "主次与画报突出第一张，胶片和相纸保留装饰框。")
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
                        .aspectRatio(1.20, contentMode: .fit).padding(6)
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
