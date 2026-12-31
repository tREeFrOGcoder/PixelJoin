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

    private let choices: [Arrangement] = [.focus, .cover, .offset, .film, .print, .grid]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("用你的照片预览。主次与画报以第一张作为主图。")
                        .font(.subheadline).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 15) {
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
                        .aspectRatio(1, contentMode: .fit).padding(7)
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
