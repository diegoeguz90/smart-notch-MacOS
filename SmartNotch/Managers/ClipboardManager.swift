import AppKit
import Combine
import Foundation
import UniformTypeIdentifiers

enum ClipboardContent: Equatable {
    case text(String)
    case image(NSImage, Data)

    static func == (lhs: ClipboardContent, rhs: ClipboardContent) -> Bool {
        switch (lhs, rhs) {
        case (.text(let a), .text(let b)):
            return a == b
        case (.image(_, let aData), .image(_, let bData)):
            return aData == bData
        default:
            return false
        }
    }
}

struct ClipboardItem: Identifiable, Equatable {
    let id: UUID
    let content: ClipboardContent
    let copiedAt: Date

    var isImage: Bool {
        if case .image = content { return true }
        return false
    }

    var textValue: String? {
        if case .text(let text) = content { return text }
        return nil
    }

    var imageValue: NSImage? {
        if case .image(let image, _) = content { return image }
        return nil
    }

    var singleLinePreview: String {
        switch content {
        case .text(let text):
            return text
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\n", with: " ")
        case .image(let image, _):
            let width = Int(image.size.width.rounded())
            let height = Int(image.size.height.rounded())
            return "Imagen (\(width)×\(height))"
        }
    }
}

/// Gestiona el historial del portapapeles (texto e imágenes) con límite configurable.
@MainActor
final class ClipboardManager: ObservableObject {
    @Published private(set) var items: [ClipboardItem] = []
    @Published var maxItems: Int {
        didSet {
            let clamped = min(max(maxItems, 1), 50)
            if maxItems != clamped {
                maxItems = clamped
                return
            }
            UserDefaults.standard.set(clamped, forKey: Keys.maxItems)
            trimItemsIfNeeded()
        }
    }
    @Published private(set) var recentlyCopiedID: UUID?

    private let pasteboard = NSPasteboard.general
    private var lastChangeCount: Int
    private var pollTimer: Timer?
    private var feedbackTask: Task<Void, Never>?

    private let storageDirectory: URL

    private enum Keys {
        static let maxItems = "smartnotch.clipboardMaxItems"
    }

    private struct StoredMetadata: Codable {
        enum Kind: String, Codable {
            case text
            case image
        }

        let id: UUID
        let kind: Kind
        let text: String?
        let imageFileName: String?
        let copiedAt: Date
    }

    init() {
        let savedMax = UserDefaults.standard.integer(forKey: Keys.maxItems)
        self.maxItems = savedMax > 0 ? min(max(savedMax, 1), 50) : 5
        self.lastChangeCount = pasteboard.changeCount

        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.storageDirectory = appSupport
            .appendingPathComponent("SmartNotch", isDirectory: true)
            .appendingPathComponent("ClipboardHistory", isDirectory: true)
        try? FileManager.default.createDirectory(at: storageDirectory, withIntermediateDirectories: true)

        loadPersistedItems()
        startMonitoring()
    }

    deinit {
        pollTimer?.invalidate()
        feedbackTask?.cancel()
    }

    func copyToPasteboard(_ item: ClipboardItem) {
        pasteboard.clearContents()

        switch item.content {
        case .text(let text):
            pasteboard.setString(text, forType: .string)
        case .image(let image, let pngData):
            let pbItem = NSPasteboardItem()
            pbItem.setData(pngData, forType: .png)
            if let tiffData = image.tiffRepresentation {
                pbItem.setData(tiffData, forType: .tiff)
            }
            pasteboard.writeObjects([pbItem])
        }

        // Evita re-capturar nuestra propia escritura como un nuevo elemento.
        lastChangeCount = pasteboard.changeCount

        feedbackTask?.cancel()
        recentlyCopiedID = item.id
        feedbackTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled else { return }
            self?.recentlyCopiedID = nil
        }
    }

    func removeItem(_ item: ClipboardItem) {
        items.removeAll { $0.id == item.id }
        deleteStoredImage(for: item.id)
        persistMetadata()
    }

    func clearAll() {
        items.removeAll()
        recentlyCopiedID = nil
        try? FileManager.default.removeItem(at: storageDirectory)
        try? FileManager.default.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
    }

    // MARK: - Monitoreo de NSPasteboard
    private func startMonitoring() {
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkPasteboardChanges()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.pollTimer = timer
    }

    private func checkPasteboardChanges() {
        let currentCount = pasteboard.changeCount
        guard currentCount != lastChangeCount else { return }
        lastChangeCount = currentCount

        guard let content = readCurrentPasteboardContent() else { return }
        insertContent(content)
    }

    private func readCurrentPasteboardContent() -> ClipboardContent? {
        let hasFileURL = pasteboard.canReadItem(withDataConformingToTypes: [NSPasteboard.PasteboardType.fileURL.rawValue])

        if !hasFileURL {
            if let imageContent = extractImageContent(from: pasteboard) {
                return imageContent
            }
        } else if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
                  let firstURL = urls.first,
                  let type = UTType(filenameExtension: firstURL.pathExtension),
                  type.conforms(to: .image),
                  let image = NSImage(contentsOf: firstURL),
                  let pngData = pngData(from: image) {
            return .image(image, pngData)
        }

        if let text = pasteboard.string(forType: .string), !text.isEmpty {
            return .text(text)
        }

        return nil
    }

    private func extractImageContent(from pasteboard: NSPasteboard) -> ClipboardContent? {
        if let pngData = pasteboard.data(forType: .png),
           let image = NSImage(data: pngData) {
            return .image(image, pngData)
        }

        if let tiffData = pasteboard.data(forType: .tiff),
           let image = NSImage(data: tiffData),
           let pngData = pngData(from: image) {
            return .image(image, pngData)
        }

        if let images = pasteboard.readObjects(forClasses: [NSImage.self]) as? [NSImage],
           let image = images.first,
           let pngData = pngData(from: image) {
            return .image(image, pngData)
        }

        return nil
    }

    private func pngData(from image: NSImage) -> Data? {
        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData) else {
            return nil
        }
        return bitmap.representation(using: .png, properties: [:])
    }

    private func insertContent(_ content: ClipboardContent) {
        if let existingIndex = items.firstIndex(where: { $0.content == content }) {
            let removed = items.remove(at: existingIndex)
            deleteStoredImage(for: removed.id)
        }

        let newItem = ClipboardItem(id: UUID(), content: content, copiedAt: Date())
        items.insert(newItem, at: 0)

        if case .image(_, let pngData) = content {
            let imageURL = storageDirectory.appendingPathComponent("\(newItem.id.uuidString).png")
            try? pngData.write(to: imageURL, options: .atomic)
        }

        trimItemsIfNeeded()
        persistMetadata()
    }

    private func trimItemsIfNeeded() {
        guard items.count > maxItems else { return }
        let removed = items.suffix(from: maxItems)
        for item in removed {
            deleteStoredImage(for: item.id)
        }
        items = Array(items.prefix(maxItems))
        persistMetadata()
    }

    // MARK: - Persistencia
    private var metadataURL: URL {
        storageDirectory.appendingPathComponent("history.json")
    }

    private func deleteStoredImage(for id: UUID) {
        let imageURL = storageDirectory.appendingPathComponent("\(id.uuidString).png")
        try? FileManager.default.removeItem(at: imageURL)
    }

    private func persistMetadata() {
        let metadata: [StoredMetadata] = items.map { item in
            switch item.content {
            case .text(let text):
                return StoredMetadata(
                    id: item.id,
                    kind: .text,
                    text: text,
                    imageFileName: nil,
                    copiedAt: item.copiedAt
                )
            case .image:
                return StoredMetadata(
                    id: item.id,
                    kind: .image,
                    text: nil,
                    imageFileName: "\(item.id.uuidString).png",
                    copiedAt: item.copiedAt
                )
            }
        }

        guard let data = try? JSONEncoder().encode(metadata) else { return }
        try? data.write(to: metadataURL, options: .atomic)
    }

    private func loadPersistedItems() {
        guard let data = try? Data(contentsOf: metadataURL),
              let metadata = try? JSONDecoder().decode([StoredMetadata].self, from: data) else {
            return
        }

        var loaded: [ClipboardItem] = []
        for entry in metadata.prefix(maxItems) {
            switch entry.kind {
            case .text:
                if let text = entry.text, !text.isEmpty {
                    loaded.append(ClipboardItem(id: entry.id, content: .text(text), copiedAt: entry.copiedAt))
                }
            case .image:
                if let fileName = entry.imageFileName {
                    let imageURL = storageDirectory.appendingPathComponent(fileName)
                    if let pngData = try? Data(contentsOf: imageURL),
                       let image = NSImage(data: pngData) {
                        loaded.append(ClipboardItem(id: entry.id, content: .image(image, pngData), copiedAt: entry.copiedAt))
                    }
                }
            }
        }
        self.items = loaded
    }
}
