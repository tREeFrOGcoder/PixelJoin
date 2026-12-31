import CoreTransferable
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The app owns only copies in its tmp directory. Never retain a security-scoped URL.
private enum Scratch {
    static let root = FileManager.default.temporaryDirectory.appendingPathComponent("PixelJoin", isDirectory: true)
    static func prepare() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true,
                                                attributes: [.protectionKey: FileProtectionType.complete])
    }

    static func copy(_ file: URL) throws -> URL {
        try prepare()
        var destination = root.appendingPathComponent(UUID().uuidString)
        if UTType(filenameExtension: file.pathExtension)?.conforms(to: .rawImage) == true {
            destination.appendPathExtension(file.pathExtension)
        }
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey]
        let properties = try file.resourceValues(forKeys: keys)
        guard properties.isRegularFile == true, properties.isSymbolicLink != true else { throw JoinError.unreadable }
        try FileManager.default.copyItem(at: file, to: destination)
        do {
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete],
                                                  ofItemAtPath: destination.path)
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
        return destination
    }
}

private struct PickedFile: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { file in
            PickedFile(url: try Scratch.copy(file.file))
        }
    }
}

struct Photo: Identifiable {
    let id = UUID()
    let source: Source
    let thumbnail: UIImage
    let preview: PreviewRaster

    init(copy url: URL) throws {
        do {
            source = try Source(url)
            let reduced = try source.thumbnail(longEdge: 768)
            preview = PreviewRaster(image: reduced, size: source.size)
            thumbnail = UIImage(cgImage: reduced)
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }
}

struct ResultFile: Identifiable {
    let id = UUID()
    let url: URL
    let size: Pixels
    let bytes: Int64
    let encoding: Encoding
    let limited: Bool
    let p3: Bool
    var format: String { encoding.name }
    var weight: String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }
}

struct Preferences: Codable, Equatable {
    var defaults = Options(linked: true, gapStyle: .thin, autoColumns: true)
    var spacingVersion: Int? = 1
    var snap = true
    var smartStart: Bool?
    static let file = URL.applicationSupportDirectory.appendingPathComponent("Preferences-v1.json")
}

@MainActor
final class Workspace: ObservableObject {
    @Published private(set) var preferences = Preferences()
    @Published var showingSettings = false
    var snap: Bool { preferences.snap }
    @Published var photos: [Photo] = [] {
        didSet {
            // Crops follow photos on swaps, list moves and removals. Geometry
            // stays with the slots unless the number of photos changes.
            guard var board = options.board, !oldValue.isEmpty, !photos.isEmpty else { return }
            let crops = Dictionary(uniqueKeysWithValues: oldValue.enumerated().map { ($0.element.id, board.crop(at: $0.offset)) })
            board.crops = photos.map { crops[$0.id] ?? Framing() }
            options.board = board
        }
    }
    @Published var options = Options()
    @Published var busy: String?
    @Published var progress = 0.0
    @Published var message: String?
    @Published var result: ResultFile?
    private var job: Task<Void, Never>?
    @Published private(set) var variants: [ResultFile] = []
    @Published var comparisonError: String?

    init() {
        if let data = try? Data(contentsOf: Preferences.file),
           let value = try? JSONDecoder().decode(Preferences.self, from: data) {
            preferences = value
            if preferences.defaults.autoColumns == nil {
                // Preserve explicitly configured grid projects on upgrade.
                preferences.defaults.autoColumns = value.defaults.columns == 2 && value.defaults.arrangement != .grid
            }
            if preferences.spacingVersion == nil {
                // Only migrate the previous factory zero. Preserve custom pixel settings.
                if value.defaults.linked && value.defaults.gap == 0 && value.defaults.outer == 0 {
                    preferences.defaults.gapStyle = .thin
                }
                preferences.spacingVersion = 1
            }
        }
        options = preferences.defaults
        // One window on iPhone. Clear interrupted imports/exports from the previous session.
        if FileManager.default.fileExists(atPath: Scratch.root.path) {
            try? FileManager.default.removeItem(at: Scratch.root)
        }
    }

    func apply(_ value: Preferences, includeLayout: Bool) throws {
        var value = value
        value.defaults.board?.crops = []
        let folder = Preferences.file.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: Preferences.file, options: .atomic)
        preferences = value
        if photos.isEmpty || includeLayout {
            options = value.defaults
        } else {
            options.encoding = value.defaults.encoding
        }
    }

    var plan: CanvasPlan? { try? CanvasPlan(photos.map(\.source.size), options) }
    var room: Int { CanvasPlan.limit - photos.count }
    var profile: String { photos.contains { $0.source.isP3 } ? "Display P3" : "sRGB" }

    func remove(at offsets: IndexSet) {
        for i in offsets { try? FileManager.default.removeItem(at: photos[i].source.url) }
        photos.remove(atOffsets: offsets)
        if photos.isEmpty { options = preferences.defaults }
        else { prepareBoard() }
    }

    private func prepareBoard() {
        guard options.arrangement == .canvas || options.board != nil else { return }
        let sizes = photos.map(\.source.size)
        guard !sizes.isEmpty else { return }
        options.board = options.board?.checked(for: sizes) ?? Board(sizes: sizes, ratio: Board.suggested(sizes))
    }

    func cancel() { job?.cancel() }

    private func finish() {
        busy = nil
        job = nil
        progress = 0
    }

    private func load(count: Int, fetch: @escaping (Int) async throws -> URL) {
        guard busy == nil, count > 0 else { return }
        guard count <= room else {
            message = "最多拼接 \(CanvasPlan.limit) 张，还能添加 \(room) 张。"
            return
        }
        let initial = photos.isEmpty && options.arrangement == .down && options.sizing == .aligned
        busy = "正在读取图片"
        job = Task {
            defer { prepareBoard(); finish() }
            var failures = 0
            var firstFailure = ""
            for i in 0..<count {
                if Task.isCancelled { break }
                busy = "正在读取第 \(i + 1) / \(count) 张"
                do {
                    let copy = try await fetch(i)
                    if Task.isCancelled {
                        try? FileManager.default.removeItem(at: copy)
                        break
                    }
                    let photo = try await Task.detached(priority: .userInitiated) { try Photo(copy: copy) }.value
                    photos.append(photo)
                } catch {
                    failures += 1
                    if failures == 1 {
                        firstFailure = (error as? JoinError)?.localizedDescription ?? JoinError.unreadable.localizedDescription
                    }
                }
                progress = Double(i + 1) / Double(count)
            }
            if initial, !Task.isCancelled, preferences.smartStart != false, photos.count >= 6,
               photos.contains(where: { $0.source.size.height * 5 < $0.source.size.width * 9 }) {
                options.arrangement = .smart
            }
            if failures > 0 && !Task.isCancelled { message = "\(failures) 张未能导入。\n\(firstFailure)" }
        }
    }

    func importPhotos(_ items: [PhotosPickerItem]) {
        load(count: items.count) { i in
            guard let file = try await items[i].loadTransferable(type: PickedFile.self) else {
                throw JoinError.unreadable
            }
            return file.url
        }
    }

    func importFiles(_ files: [URL]) {
        load(count: files.count) { i in
            let file = files[i]
            return try await Task.detached(priority: .userInitiated) {
                let scoped = file.startAccessingSecurityScopedResource()
                defer { if scoped { file.stopAccessingSecurityScopedResource() } }
                return try Scratch.copy(file)
            }.value
        }
    }

    func sample() {
        guard photos.isEmpty, busy == nil else { return }
        let prefs = preferences.defaults
        options = Options(arrangement: .grid, columns: prefs.columns, gap: prefs.gap, linked: prefs.linked,
                          outer: prefs.outer, encoding: prefs.encoding, gapStyle: prefs.gapStyle,
                          autoColumns: prefs.autoColumns, gridWhole: prefs.gridWhole)
        var total = 4
        #if DEBUG && targetEnvironment(simulator)
        let camera = ProcessInfo.processInfo.arguments.contains("-camera")
        if camera {
            // Keep the camera QA fixture independent of any saved UI-test settings.
            preferences = Preferences()
            options = preferences.defaults
            options.encoding = Encoding(preset:.balanced)
        }
        if camera || ProcessInfo.processInfo.arguments.contains("-nine") {
            total = 9
            options.arrangement = .down
        }
        #endif
        let nine = total == 9
        load(count: total) { i in
            try await Task.detached(priority: .userInitiated) {
                try Scratch.prepare()
                let url = Scratch.root.appendingPathComponent(UUID().uuidString)
                guard var sample = UIImage(named: "Lake\(i % 4)") else { throw JoinError.unreadable }
                #if DEBUG && targetEnvironment(simulator)
                if camera {
                    try autoreleasepool { try CameraFixture.write(index: i, art: sample, to: url) }
                    return url
                }
                if nine, let frame = sample.cgImage?.cropping(to: CGRect(x: 175, y: 0, width: 450, height: 600)) {
                    sample = UIImage(cgImage: frame)
                }
                #endif
                guard let data = sample.pngData() else { throw JoinError.unreadable }
                try data.write(to: url, options: .completeFileProtection)
                return url
            }.value
        }
    }

    func discardResult() {
        for file in variants { try? FileManager.default.removeItem(at: file.url) }
        variants.removeAll()
        comparisonError = nil
    }

    func export() { generate(options.encoding) }

    func generate(_ encoding: Encoding) {
        guard busy == nil, !variants.contains(where: { $0.format == encoding.name }) else { return }
        var layout = options
        layout.encoding = encoding
        let settings = layout
        let inputs = photos.map(\.source)
        let comparing = result != nil
        comparisonError = nil
        func report(_ error: JoinError) {
            if comparing { comparisonError = error.localizedDescription }
            else { message = error.localizedDescription }
        }
        guard let plan = try? CanvasPlan(inputs.map(\.size), settings), plan.fits else {
            report(.oversizedOutput)
            return
        }
        let url = Scratch.root.appendingPathComponent("PixelJoin-\(UUID().uuidString.prefix(8)).\(settings.encoding.suffix)")
        busy = "正在生成 \(settings.encoding.name)"
        job = Task {
            defer { finish() }
            let worker = Task.detached(priority: .userInitiated) { [self] in
                try Composer.export(inputs, options: settings, to: url) { value in
                    Task { @MainActor in
                        if self.busy != nil { self.progress = value }
                    }
                }
                return try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            }
            do {
                let bytes = try await withTaskCancellationHandler {
                    try await worker.value
                } onCancel: {
                    worker.cancel()
                }
                try Task.checkCancellation()
                let file = ResultFile(url: url, size: plan.size, bytes: Int64(bytes), encoding: encoding,
                                      limited: plan.limited, p3: inputs.contains(where: \.isP3))
                variants.append(file)
                if !comparing { result = file }
            } catch {
                try? FileManager.default.removeItem(at: url)
                if !Task.isCancelled {
                    report(error as? JoinError ?? .write)
                }
            }
        }
    }
}
