import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: Workspace
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Preferences
    @State private var applyLayout = false
    @State private var about = false
    @State private var saveFailed = false

    init(model: Workspace) {
        self.model = model
        _draft = State(initialValue: model.preferences)
    }

    private var encoding: Encoding { draft.defaults.encoding }
    private var projected: CanvasPlan? {
        var layout = applyLayout ? draft.defaults : model.options
        layout.encoding = encoding
        return try? CanvasPlan(model.photos.map(\.source.size), layout)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("导出画质", selection: $draft.defaults.encoding.preset) {
                        ForEach(QualityPreset.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                    if encoding.preset == .custom {
                        Picker("压缩格式", selection: Binding(get: { encoding.customCodec ?? .jpeg },
                                                          set: { draft.defaults.encoding.customCodec = $0 })) {
                            ForEach(PhotoCodec.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        HStack {
                            Text("质量")
                            Slider(value: Binding(get: { Double(encoding.customQuality) },
                                                  set: { draft.defaults.encoding.customQuality = Int($0) }),
                                   in: 45...100, step: 1)
                            Text("\(encoding.quality)%").monospacedDigit()
                        }
                        Picker("最长边", selection: $draft.defaults.encoding.customEdge) {
                            ForEach([1024, 2048, 3072, 4096, 6144, 8192, 12288, 16384], id: \.self) { value in
                                Text("\(String(value)) px").tag(value)
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(encoding.summary).font(.subheadline.weight(.medium)).foregroundStyle(Color.pine)
                        if let projected {
                            Text(projected.fits ? "本次导出  \(projected.size.label) px" : "超出当前尺寸上限")
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                } header: { Text("导出画质") } footer: {
                    Text(encoding.lossy
                         ? "精细使用 HEIC，均衡和小文件使用 JPEG。百分比是编码质量设置。二者均有损，透明区转白，最多 4,800 万像素。导出后可对比文件体积和 100% 细节。"
                         : "PNG 无损编码并保留透明度。照片较多时，可试精细 HEIC。导出后可从原图重新生成不同格式做对比。")
                }
                Section {
                    Toggle("拖动吸附", isOn: $draft.snap)
                } footer: { Text("长按照片，拖到另一张上松手交换。吸附开启后，靠近照片边缘也能选中，画布分隔线可吸附到等分点和邻边。") }
                Section {
                    Picker("默认布局", selection: $draft.defaults.arrangement) {
                        ForEach(Arrangement.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    if !draft.defaults.arrangement.creative {
                        Picker("尺寸", selection: $draft.defaults.sizing) {
                            ForEach(Sizing.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                    }
                    if draft.defaults.arrangement == .down && draft.defaults.sizing == .aligned {
                        Toggle("初选 6 张以上照片时自适应", isOn: Binding(
                            get: { draft.smartStart ?? true }, set: { draft.smartStart = $0 }))
                    }
                    if draft.defaults.arrangement == .grid {
                        Stepper("网格列数   \(draft.defaults.columns)", value: $draft.defaults.columns, in: 2...8)
                    }
                    Picker("默认底色", selection: $draft.defaults.paper) {
                        ForEach(Paper.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    if draft.defaults.arrangement.isPoster {
                        Text("构图和轻裁在选入 6 张及以上时生效。").font(.caption).foregroundStyle(.secondary)
                        PosterControls(options: $draft.defaults, many: true)
                    } else {
                        SpacingControls(options: $draft.defaults, plan: try? CanvasPlan(model.photos.map(\.source.size), draft.defaults))
                    }
                    if !model.photos.isEmpty {
                        Button("保存当前排版为默认值") {
                            let saved = encoding
                            draft.defaults = model.options
                            draft.defaults.encoding = saved
                        }
                        Toggle("将默认排版应用到当前拼图", isOn: $applyLayout)
                    }
                } header: { Text("新建拼图") } footer: {
                    Text("细、中、粗分别按成图短边的 0.5%、1%、2% 计算，选自定可指定像素。默认排版用于下次选图，单张照片的取景不保存为默认值。")
                }
                Section {
                    Button { about = true } label: { Label("使用说明与隐私", systemImage: "info.circle") }
                    Button("恢复默认设置") { draft = Preferences() }
                }
            }
            .navigationTitle("设置").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        do {
                            try model.apply(draft, includeLayout: applyLayout)
                            dismiss()
                        } catch { saveFailed = true }
                    }.accessibilityIdentifier("applySettings")
                }
            }
            .sheet(isPresented: $about) { AboutView() }
            .alert("无法保存设置，请检查可用空间。", isPresented: $saveFailed) { Button("好") {} }
        }
    }
}
