import AppKit
import Foundation
import QuickLookThumbnailing

struct ShelfItem: Identifiable, Equatable {
    let id: UUID
    let name: String
    let originalURL: URL
    let storedURL: URL
    let addedAt: Date
    var thumbnail: NSImage

    static func == (lhs: ShelfItem, rhs: ShelfItem) -> Bool {
        lhs.id == rhs.id && lhs.storedURL == rhs.storedURL
    }
}

/// Gestiona la bandeja temporal de archivos (Drag & Drop entrada/salida).
@MainActor
final class ShelfManager: ObservableObject {
    @Published var items: [ShelfItem] = []

    private let shelfDirectory: URL

    init() {
        let base = FileManager.default.temporaryDirectory
        self.shelfDirectory = base.appendingPathComponent("SmartNotchShelf", isDirectory: true)
        try? FileManager.default.createDirectory(at: shelfDirectory, withIntermediateDirectories: true)
    }

    func addFiles(urls: [URL]) {
        for url in urls {
            // Evitar duplicados exactos si ya está en la bandeja
            if items.contains(where: { $0.originalURL == url }) {
                continue
            }

            let id = UUID()
            let itemDir = shelfDirectory.appendingPathComponent(id.uuidString, isDirectory: true)
            let destURL = itemDir.appendingPathComponent(url.lastPathComponent)

            var finalURL = url
            do {
                try FileManager.default.createDirectory(at: itemDir, withIntermediateDirectories: true)
                if FileManager.default.fileExists(atPath: destURL.path) {
                    try FileManager.default.removeItem(at: destURL)
                }
                try FileManager.default.copyItem(at: url, to: destURL)
                finalURL = destURL
            } catch {
                // Si falla la copia (ej. permisos), usar URL original como respaldo
                finalURL = url
            }

            let baseIcon = NSWorkspace.shared.icon(forFile: finalURL.path)
            baseIcon.size = NSSize(width: 48, height: 48)

            let item = ShelfItem(
                id: id,
                name: url.lastPathComponent,
                originalURL: url,
                storedURL: finalURL,
                addedAt: Date(),
                thumbnail: baseIcon
            )
            items.insert(item, at: 0)
            loadThumbnail(for: id, url: finalURL)
        }
    }

    func removeItem(_ item: ShelfItem) {
        items.removeAll { $0.id == item.id }
        let itemDir = shelfDirectory.appendingPathComponent(item.id.uuidString, isDirectory: true)
        try? FileManager.default.removeItem(at: itemDir)
    }

    func clearAll() {
        items.removeAll()
        try? FileManager.default.removeItem(at: shelfDirectory)
        try? FileManager.default.createDirectory(at: shelfDirectory, withIntermediateDirectories: true)
    }

    private func loadThumbnail(for id: UUID, url: URL) {
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: CGSize(width: 96, height: 96),
            scale: NSScreen.main?.backingScaleFactor ?? 2.0,
            representationTypes: .thumbnail
        )
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] representation, _ in
            guard let cgImage = representation?.cgImage else { return }
            let image = NSImage(cgImage: cgImage, size: NSSize(width: 48, height: 48))
            Task { @MainActor [weak self] in
                guard let self, let index = self.items.firstIndex(where: { $0.id == id }) else { return }
                self.items[index].thumbnail = image
            }
        }
    }
}
