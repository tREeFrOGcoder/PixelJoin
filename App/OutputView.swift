import Photos
import SwiftUI

struct OutputView: View {
    @ObservedObject var model: Workspace
    let first: ResultFile
    @Environment(\.dismiss) private var dismiss
    @State private var current: ResultFile?
    @State private var writing = false
    @State private var album = Set<UUID>()
    @State private var folder = Set<UUID>()
    @State private var pickingFolder = false
    @State private var problem: String?
    private var file: ResultFile { current ?? first }
    private var saved: Bool { album.contains(file.id) }
    private var savedFile: Bool { folder.contains(file.id) }
    private var blocked: Bool { writing || model.busy != nil }
    private var choices: [Encoding] {
        [Encoding(), Encoding(preset: .fine), Encoding(preset: .custom, customQuality: 95, customEdge: 16384)]
    }
    private var comparison: String {
        let reference = model.variants.first { $0.format == "PNG" } ?? first
        guard reference.id != file.id, reference.bytes > 0 else {
            return "点选其他格式，从原图生成并对比大小"
        }
        let delta = Int((100 * (1 - Double(file.bytes)/Double(reference.bytes))).rounded())
        let change = delta == 0 ? "体积相近" : "\(delta > 0 ? "小" : "大") \(abs(delta))%"
        return "比 \(reference.format) \(change)  ·  \(file.size == reference.size ? "像素尺寸相同" : "像素尺寸不同")"
    }

    private var formats: some View {
        HStack(spacing: 8) {
            ForEach(choices, id: \.name) { encoding in
                let variant = model.variants.first { $0.format == encoding.name }
                let active = file.format == encoding.name
                let quality = variant?.encoding.quality ?? encoding.quality
                Button {
                    problem = nil
                    model.comparisonError = nil
                    if let variant { current = variant }
                    else { model.generate(encoding) }
                } label: {
                    VStack(spacing: 6) {
                        Text(encoding.lossy ? "\(encoding.name) \(quality)" : "PNG 无损")
                            .font(.subheadline.bold())
                        Text(variant?.weight ?? "点击生成").font(.caption.monospacedDigit())
                    }
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .foregroundStyle(active ? .white : Color.primary)
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .background(active ? Color(red: 0.015, green: 0.36, blue: 0.32) : Color.gray.opacity(0.1), in: .rect(cornerRadius: 12))
                }.buttonStyle(.plain).accessibilityIdentifier("variant-\(encoding.name)")
            }
        }.disabled(blocked)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 13) {
                    VStack(spacing: 5) {
                        Text("\(file.format) 已生成").font(.title2.bold())
                        Text("\(file.size.label) px  ·  \(file.weight)")
                            .font(.headline.monospacedDigit()).foregroundStyle(Color.pine)
                        let setting = file.encoding.lossy ? "质量 \(file.encoding.quality)%" : "无损编码"
                        Text("\(setting)  ·  \(model.profile)  ·  \(file.limited ? "已按上限缩小" : "未额外缩图")")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    ExportDetail(file: file)
                    formats
                    if let busy = model.busy {
                        HStack {
                            ProgressView(busy, value: model.progress).font(.caption)
                            Button("取消", action: model.cancel)
                        }
                    } else if let error = model.comparisonError {
                        Text(error).font(.footnote).foregroundStyle(.orange)
                    } else {
                        Text(comparison).font(.footnote).foregroundStyle(.secondary)
                    }
                    Button(action: save) {
                        Label(writing ? "正在保存…" : saved ? "已存入相册" : "保存到相册",
                              systemImage: saved ? "checkmark" : "photo.badge.plus")
                    }.buttonStyle(MainButton()).disabled(blocked || saved)
                    HStack(spacing: 16) {
                        Button { pickingFolder = true } label: {
                            Label(savedFile ? "已存到文件" : "存到文件", systemImage: "folder")
                                .frame(maxWidth: .infinity, minHeight: 40)
                        }
                        ShareLink(item: file.url) {
                            Label("分享", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity, minHeight: 40)
                        }
                    }.font(.headline).buttonStyle(.bordered).disabled(blocked)
                    if let problem {
                        Text(problem).font(.footnote).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    } else if !saved && !savedFile {
                        Text("关闭前请先保存。存到「文件」可保留完整导出文件。")
                            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                }.padding(.horizontal, 24).padding(.vertical, 12)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }.disabled(blocked)
                }
            }
        }
        .interactiveDismissDisabled(blocked)
        .onChange(of: model.variants.count) { before, after in
            if after > before { current = model.variants.last }
        }
        .presentationDetents([.large])
        .sheet(isPresented: $pickingFolder) {
            SaveToFiles(url: file.url) { success in
                if success { folder.insert(file.id) }
                pickingFolder = false
            }.ignoresSafeArea()
        }
    }

    private func save() {
        guard !blocked && !saved else { return }
        writing = true
        problem = nil
        Task {
            defer { writing = false }
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                problem = JoinError.access.localizedDescription
                return
            }
            do {
                let url = file.url
                try await PHPhotoLibrary.shared().performChanges {
                    let request = PHAssetCreationRequest.forAsset()
                    request.addResource(with: .photo, fileURL: url, options: nil)
                }
                album.insert(file.id)
            } catch {
                problem = "相册未能保存此图片。超长图片可能不受相册支持，请尝试「存到文件」。"
            }
        }
    }
}

private struct SaveToFiles: UIViewControllerRepresentable {
    let url: URL
    let done: (Bool) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(done) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forExporting: [url], asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let done: (Bool) -> Void
        init(_ done: @escaping (Bool) -> Void) { self.done = done }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            done(!urls.isEmpty)
        }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { done(false) }
    }
}
