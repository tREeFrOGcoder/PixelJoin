import Photos
import SwiftUI

struct OutputView: View {
    let file: ResultFile
    @Environment(\.dismiss) private var dismiss
    @State private var writing = false
    @State private var saved = false
    @State private var pickingFolder = false
    @State private var savedFile = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 48)).foregroundStyle(Color.pine)
                    VStack(spacing: 7) {
                        Text("\(file.format) 已生成").font(.title2.bold())
                        Text("\(file.size.label) px  ·  \(ByteCountFormatter.string(fromByteCount: file.bytes, countStyle: .file))")
                            .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    Button(action: save) {
                        Label(writing ? "正在保存…" : saved ? "已存入相册" : "保存到相册",
                              systemImage: saved ? "checkmark" : "photo.badge.plus")
                    }.buttonStyle(MainButton()).disabled(writing || saved)
                    HStack(spacing: 16) {
                        Button { pickingFolder = true } label: {
                            Label(savedFile ? "已存到文件" : "存到文件", systemImage: "folder")
                                .frame(maxWidth: .infinity, minHeight: 40)
                        }
                        ShareLink(item: file.url) {
                            Label("分享", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity, minHeight: 40)
                        }
                    }.font(.headline).buttonStyle(.bordered).disabled(writing)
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
                    Button("完成") { dismiss() }.disabled(writing)
                }
            }
        }
        .interactiveDismissDisabled(writing)
        .presentationDetents([.height(460), .large])
        .sheet(isPresented: $pickingFolder) {
            SaveToFiles(url: file.url) { success in
                if success { savedFile = true }
                pickingFolder = false
            }.ignoresSafeArea()
        }
    }

    private func save() {
        guard !writing && !saved else { return }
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
                saved = true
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
