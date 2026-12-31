import PhotosUI
import SwiftUI

struct StudioView: View {
    @ObservedObject var model: Workspace
    @State private var picker = false
    @State private var files = false
    @State private var sorting = false
    @State private var closeProject = false
    @State private var fullScreen = false
    @State private var selection: [PhotosPickerItem] = []

    var body: some View {
        ZStack {
            Color.canvas.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                if let plan = model.plan {
                    EditorView(model: model, plan: plan, picker: $picker, files: $files,
                               sorting: $sorting, fullScreen: $fullScreen)
                } else {
                    StartView(picker: $picker, files: $files, tryDemo: model.sample)
                }
            }.disabled(model.busy != nil)
            if let busy = model.busy {
                Color.black.opacity(0.25).ignoresSafeArea()
                VStack(spacing: 16) {
                    Text(busy).font(.headline)
                    ProgressView(value: model.progress)
                    Button("取消", action: model.cancel).frame(minHeight: 36)
                }.padding(24).frame(maxWidth: 265).background(.regularMaterial, in: .rect(cornerRadius: 24))
            }
        }
        .photosPicker(isPresented: $picker, selection: $selection, maxSelectionCount: max(1, model.room),
                      selectionBehavior: .ordered, matching: .images, preferredItemEncoding: .current)
        .onChange(of: selection) { _, items in
            if !items.isEmpty {
                model.importPhotos(items)
                selection = []
            }
        }
        .fileImporter(isPresented: $files, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): model.importFiles(urls)
            case .failure: model.message = "无法打开所选文件，请先确认文件已下载。"
            }
        }
        .sheet(isPresented: $model.showingSettings) { SettingsView(model: model) }
        .sheet(isPresented: $sorting) { OrderView(model: model) }
        .sheet(item: $model.result, onDismiss: model.discardResult) { result in OutputView(model: model, first: result) }
        .fullScreenCover(isPresented: $fullScreen) {
            if let plan = model.plan {
                InspectView(model: model, plan: plan)
            }
        }
        .alert("原像拼图", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button("好") { model.message = nil }
        } message: { Text(model.message ?? "") }
        .confirmationDialog("清空当前拼图？", isPresented: $closeProject, titleVisibility: .visible) {
            Button("清空拼图", role: .destructive) { model.remove(at: IndexSet(model.photos.indices)) }
            Button("取消", role: .cancel) {}
        } message: { Text("只移除本次选中的临时副本，原图不受影响。") }
        #if DEBUG && targetEnvironment(simulator)
        .task {
            if ProcessInfo.processInfo.arguments.contains("-demo") { model.sample() }
            if ProcessInfo.processInfo.arguments.contains("-settings") { model.showingSettings = true }
        }
        #endif
    }

    private var header: some View {
        HStack(spacing: 10) {
            if model.photos.isEmpty {
                Image(systemName: "square.grid.2x2.fill").font(.title3.weight(.bold)).foregroundStyle(Color.pine)
                Text("PixelJoin").font(.system(.title3, design: .rounded, weight: .bold))
            } else {
                Button { closeProject = true } label: {
                    Image(systemName: "xmark").font(.headline).frame(width: 42, height: 42)
                        .background(.quaternary, in: .circle)
                }.accessibilityLabel("清空拼图")
                Spacer()
                Text("原像拼图").font(.headline)
            }
            Spacer()
            Button { model.showingSettings = true } label: {
                Image(systemName: "gearshape").font(.title2).frame(width: 42, height: 44)
            }.accessibilityLabel("设置").accessibilityIdentifier("settings")
        }.foregroundStyle(Color.ink).padding(.leading, 20).padding(.trailing, 14).padding(.vertical, 6)
    }
}

private struct StartView: View {
    @Binding var picker: Bool
    @Binding var files: Bool
    let tryDemo: () -> Void

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 24)
                    Button(action: tryDemo) {
                        VStack(spacing: 5) {
                            ForEach(0..<2) { row in
                                HStack(spacing: 5) {
                                    ForEach(0..<2) { col in
                                        Image("Lake\(row*2+col)").resizable().aspectRatio(4/3, contentMode: .fit)
                                            .clipShape(.rect(cornerRadius: 6))
                                    }
                                }
                            }
                        }
                        .padding(9).background(Color.white, in: .rect(cornerRadius: 15))
                        .shadow(color: .black.opacity(0.12), radius: 18, y: 10)
                        .rotationEffect(.degrees(-4))
                    }
                    .buttonStyle(.plain).accessibilityLabel("打开示例拼图")
                    .frame(maxWidth: min(335, proxy.size.width * 0.76, max(226, proxy.size.height * 0.42)))
                    .padding(.vertical, 20)
                    Spacer(minLength: 26)
                    Text("原像拼图").font(.system(size: 38, weight: .bold, design: .rounded)).foregroundStyle(Color.ink)
                    Text("自动对齐，高清拼接，支持无损 PNG")
                        .font(.subheadline).foregroundStyle(.secondary).padding(.top, 10)
                        .multilineTextAlignment(.center)
                    Spacer(minLength: 32)
                    VStack(spacing: 12) {
                        Button { picker = true } label: {
                            Label("选择照片", systemImage: "photo.on.rectangle.angled")
                        }.buttonStyle(MainButton()).accessibilityIdentifier("pickPhotos")
                        HStack(spacing: 0) {
                            Button { files = true } label: {
                                Label("从文件导入", systemImage: "folder")
                                    .frame(maxWidth: .infinity, minHeight: 50)
                            }
                            Divider().frame(height: 17)
                            Button(action: tryDemo) {
                                Label("试试示例", systemImage: "square.grid.2x2")
                                    .frame(maxWidth: .infinity, minHeight: 50)
                            }.accessibilityIdentifier("sample")
                        }.font(.subheadline.weight(.semibold))
                    }.frame(maxWidth: 420)
                    Spacer(minLength: 20)
                    Label("本机处理 · 只使用你选择的图片", systemImage: "lock")
                        .font(.footnote).foregroundStyle(.secondary).padding(.bottom, 18)
                }.padding(.horizontal, 26).frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }.scrollBounceBehavior(.basedOnSize)
        }
    }
}

private struct OrderView: View {
    @ObservedObject var model: Workspace
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(model.photos.enumerated()), id: \.element.id) { i, photo in
                    HStack(spacing: 14) {
                        Image(uiImage: photo.thumbnail).resizable().scaledToFill()
                            .frame(width: 52, height: 52).clipShape(.rect(cornerRadius: 7))
                        VStack(alignment: .leading, spacing: 4) {
                            Text("第 \(i + 1) 张").font(.headline)
                            Text(photo.source.size.label).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete { indices in
                    model.remove(at: indices)
                    if model.photos.isEmpty { dismiss() }
                }
                .onMove { source, destination in
                    model.photos.move(fromOffsets: source, toOffset: destination)
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("排序与移除").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section("高清对齐与原尺寸") {
                    Text("先按顺序选择照片，或从「文件」导入。长按照片拖至另一张上即可交换，松手前移出画布可取消。点缩略图可排序和移除。点画布放大后也可拖换。")
                    Text("首次选择 6 张及以上普通照片时，默认从竖拼切到自适应，按照片比例排布。全是长截图时仍竖拼。可在设置中关闭。所有布局先完整显示。点预览可选择适宽或适高，放大后可滚动。")
                    Text("默认高清对齐。竖拼以最宽的一张为准，横拼以最高的一张为准，网格默认按张数选择列数，等格铺满会裁掉比例不合的边缘。选「整图留边」保留全图。小图放大不会产生额外细节，过大时会提示已调整尺寸。")
                }
                Section("画布与分格") {
                    Text("选图后点「画布」。等面积让每张分到一样大的区域。九张图在排版第一行固定显示等面积、错行、错列、回旋、环抱。少裁等额外方案会按照片比例出现。换画幅时可自动重排，也可点右上方的锁保留分格。")
                    Text("点选照片，拖白色把手。局部只移动相接的格子，整线会一直移到这条线的两端。靠近中线、三分线、相邻边界时自动吸附。可撤销重做，取消会放弃这次编辑。")
                    Text("取景时单指平移、双指放大，可顺时针旋转 90°。放大看仅放大编辑视图。整图会保留完整画面，比例不合时留白。长按换位会带走该照片的取景设置。")
                    Text("默认细间距按成图短边的 0.5% 计算，中和粗为 1% 和 2%。自定可分别调内外像素。可在设置里更改下次的默认间距。")
                }
                Section("按需切换") {
                    Text("原尺寸 PNG 保留每张图的像素尺寸，不一致时用留白对齐。创意模板会自动缩放，排在前面的照片优先作主图。HEIC 和 JPEG 设置可能进一步缩小画布。")
                }
                Section("设计款") {
                    Text("设计款的画幅和装帧独立于常规模板的内间距。外框只在画幅外另外增加。6 张起，点「调整」可选均衡、主图或双栏构图。自动画幅按原图比例排版，双栏使用长画幅。轻裁尽量保留画面，整图取消异形裁切和旋转，铺满允许更多裁切。文字可关闭。")
                }
                Section("压缩与色彩") {
                    Text("导出重新读取所选文件，可选择无损 PNG 或有损 HEIC、JPEG。导出后点击格式对比实测大小，点图检查原像素。输出为 8 位 SDR，含 Display P3 照片时使用 P3，否则使用 sRGB。混合色域、半透明像素或高位深转换可能引起色值变化。")
                    Text("处理系统交付的静态画面。DNG 和受支持的 RAW 用系统 RAW 解码器显影，可能与相机预览或「照片」里的编辑效果不同。原始 RAW 数据、实况动态部分、HDR 增益图和拍摄位置等元数据不会写入拼图。")
                }
                Section("本机处理") {
                    Text("仅保存到相册时请求添加权限。临时副本在移除图片、清空拼图或下次启动时清理。系统选择器可能下载你选中的 iCloud 原图。")
                    Text("每次最多 30 张，单张上限 6,400 万像素，PNG 画布上限 2.56 亿像素，JPEG、HEIC 上限 4,800 万像素，设计款上限 3,600 万像素。大图需要额外临时空间。请在前台完成导出，超长图建议存到「文件」。")
                }
            }
            .navigationTitle("关于原像拼图").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}
