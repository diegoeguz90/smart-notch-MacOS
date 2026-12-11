import AppKit
import Combine
import SwiftUI

/// Subclase de `NSPanel` flotante que nunca roba foco al usuario y se sitúa sobre la barra de menú.
final class NotchPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = false
        self.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 1)
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        self.isMovable = false
        self.isMovableByWindowBackground = false
        self.hidesOnDeactivate = false
        self.acceptsMouseMovedEvents = true
        self.ignoresMouseEvents = false
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Contenedor AppKit que gestiona `NSTrackingArea` y `NSDraggingDestination` para el notch.
final class NotchTrackingContainerView: NSView {
    var onMouseEntered: (() -> Void)?
    var onMouseExited: (() -> Void)?
    var onDragEntered: (() -> Void)?
    var onDragExited: (() -> Void)?
    var onFilesDropped: (([URL]) -> Void)?

    private var trackingArea: NSTrackingArea?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        var types: [NSPasteboard.PasteboardType] = [.fileURL, .URL, .png, .tiff]
        types.append(contentsOf: NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) })
        registerForDraggedTypes(types)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onMouseEntered?()
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onMouseExited?()
    }

    // MARK: - NSDraggingDestination
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard canAcceptDrag(from: sender.draggingPasteboard) else { return [] }
        onDragEntered?()
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        canAcceptDrag(from: sender.draggingPasteboard) ? .copy : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        onDragExited?()
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let pasteboard = sender.draggingPasteboard

        // 1. Archivos o carpetas locales
        let fileURLs = extractFileURLs(from: pasteboard)
        if !fileURLs.isEmpty {
            onFilesDropped?(fileURLs)
            return true
        }

        // 2. Promesas de archivo (Safari, Chrome, Fotos, Mail)
        if let promiseReceivers = pasteboard.readObjects(forClasses: [NSFilePromiseReceiver.self], options: nil) as? [NSFilePromiseReceiver],
           !promiseReceivers.isEmpty {
            let dropDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("SmartNotchPromises", isDirectory: true)
            try? FileManager.default.createDirectory(at: dropDir, withIntermediateDirectories: true)

            let queue = OperationQueue()
            for receiver in promiseReceivers {
                receiver.receivePromisedFiles(atDestination: dropDir, options: [:], operationQueue: queue) { [weak self] url, error in
                    guard error == nil else { return }
                    DispatchQueue.main.async {
                        self?.onFilesDropped?([url])
                    }
                }
            }
            return true
        }

        // 3. Datos de imagen directos (arrastre desde navegador)
        if let imageURL = saveImageDataFromPasteboard(pasteboard) {
            onFilesDropped?([imageURL])
            return true
        }

        // 4. URL remota (imagen web o enlace)
        if let remoteURL = extractRemoteURL(from: pasteboard) {
            handleRemoteURLDrop(remoteURL)
            return true
        }

        return false
    }

    private func canAcceptDrag(from pasteboard: NSPasteboard) -> Bool {
        if !extractFileURLs(from: pasteboard).isEmpty { return true }
        if pasteboard.canReadObject(forClasses: [NSFilePromiseReceiver.self], options: nil) { return true }
        if pasteboard.availableType(from: [.png, .tiff]) != nil { return true }
        if extractRemoteURL(from: pasteboard) != nil { return true }
        return false
    }

    private func extractFileURLs(from pasteboard: NSPasteboard) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        return pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
    }

    private func extractRemoteURL(from pasteboard: NSPasteboard) -> URL? {
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] ?? []
        return urls.first(where: { !$0.isFileURL && ($0.scheme == "http" || $0.scheme == "https") })
    }

    private func saveImageDataFromPasteboard(_ pasteboard: NSPasteboard) -> URL? {
        guard let image = NSImage(pasteboard: pasteboard),
              let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let pngData = bitmap.representation(using: .png, properties: [:]) else {
            return nil
        }

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("SmartNotchDrops", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fileURL = dir.appendingPathComponent("Imagen-\(Int(Date().timeIntervalSince1970)).png")
        do {
            try pngData.write(to: fileURL)
            return fileURL
        } catch {
            return nil
        }
    }

    private func handleRemoteURLDrop(_ url: URL) {
        Task {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("SmartNotchDrops", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

            // Intentar descargar si es una imagen/archivo directo; si no, guardar como .webloc
            if let (data, response) = try? await URLSession.shared.data(from: url),
               let mime = (response as? HTTPURLResponse)?.mimeType,
               mime.hasPrefix("image/") {
                let ext = mime.components(separatedBy: "/").last?.components(separatedBy: ";").first ?? "png"
                let name = url.lastPathComponent.isEmpty ? "Imagen-\(Int(Date().timeIntervalSince1970)).\(ext)" : url.lastPathComponent
                let fileURL = dir.appendingPathComponent(name.contains(".") ? name : "\(name).\(ext)")
                if (try? data.write(to: fileURL)) != nil {
                    await MainActor.run { [weak self] in
                        self?.onFilesDropped?([fileURL])
                    }
                    return
                }
            }

            let hostName = url.host ?? "Enlace"
            let weblocURL = dir.appendingPathComponent("\(hostName).webloc")
            let plist: [String: Any] = ["URL": url.absoluteString]
            if let plistData = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) {
                try? plistData.write(to: weblocURL)
                await MainActor.run { [weak self] in
                    self?.onFilesDropped?([weblocURL])
                }
            }
        }
    }
}

/// Controlador principal de ventanas del notch: detecta pantallas, posiciona paneles y coordina hover/drag.
@MainActor
final class NotchWindowController {
    private let viewModel: NotchViewModel
    private var panels: [CGDirectDisplayID: NotchPanel] = [:]
    private var metricsByScreen: [CGDirectDisplayID: NotchMetrics] = [:]

    private var hoverWorkItem: DispatchWorkItem?
    private var collapseResizeWorkItem: DispatchWorkItem?
    private var screenObserver: NSObjectProtocol?
    private var keyMonitor: Any?
    private var cancellables = Set<AnyCancellable>()

    init(viewModel: NotchViewModel) {
        self.viewModel = viewModel

        viewModel.onScreenModeChanged = { [weak self] in
            self?.rebuildPanels()
        }
        viewModel.onExpansionChanged = { [weak self] expanded in
            self?.updatePanelFrames(expanded: expanded)
        }

        // Si cambian las alas activas (música/timer/bandeja) estando colapsado, ajustar el frame colapsado.
        viewModel.objectWillChange
            .debounce(for: .milliseconds(50), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, !self.viewModel.isExpanded else { return }
                self.updatePanelFrames(expanded: false)
            }
            .store(in: &cancellables)

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.rebuildPanels()
            }
        }

        setupKeyboardShortcuts()
        rebuildPanels()
    }

    deinit {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
    }

    private func setupKeyboardShortcuts() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            // Cmd + Shift + I para fijar/desfijar la isla
            if event.modifierFlags.contains([.command, .shift]),
               event.charactersIgnoringModifiers?.lowercased() == "i" {
                self.viewModel.togglePin()
                return nil
            }
            // Escape para colapsar/desfijar
            if event.keyCode == 53, self.viewModel.isExpanded {
                self.viewModel.isPinned = false
                self.viewModel.setExpanded(false)
                return nil
            }
            return event
        }
    }

    func rebuildPanels() {
        for panel in panels.values {
            panel.orderOut(nil)
        }
        panels.removeAll()
        metricsByScreen.removeAll()

        let targetScreens = selectTargetScreens()
        for screen in targetScreens {
            guard let displayID = screenID(for: screen) else { continue }
            let metrics = NotchMetrics.measure(screen: screen)
            metricsByScreen[displayID] = metrics

            let initialFrame = metrics.panelFrame(
                for: screen,
                isExpanded: viewModel.isExpanded,
                hasActiveWings: viewModel.hasActiveWings
            )

            let panel = NotchPanel(contentRect: initialFrame)
            let container = NotchTrackingContainerView(frame: NSRect(origin: .zero, size: initialFrame.size))
            container.autoresizingMask = [.width, .height]

            container.onMouseEntered = { [weak self] in
                self?.handleMouseEntered()
            }
            container.onMouseExited = { [weak self] in
                self?.handleMouseExited()
            }
            container.onDragEntered = { [weak self] in
                self?.handleDragEntered()
            }
            container.onDragExited = { [weak self] in
                self?.handleDragExited()
            }
            container.onFilesDropped = { [weak self] urls in
                self?.handleFilesDropped(urls)
            }

            let rootView = NotchContainerView(viewModel: viewModel, metrics: metrics)
            let hostingView = NSHostingView(rootView: rootView)
            hostingView.frame = container.bounds
            hostingView.autoresizingMask = [.width, .height]
            container.addSubview(hostingView)

            panel.contentView = container
            panel.orderFrontRegardless()
            panels[displayID] = panel
        }
    }

    private func selectTargetScreens() -> [NSScreen] {
        let all = NSScreen.screens
        guard !all.isEmpty else { return [] }

        switch viewModel.screenDisplayMode {
        case .allScreens:
            return all
        case .mainScreen:
            return [NSScreen.main ?? all[0]]
        case .notchScreen:
            if let notched = all.first(where: { $0.safeAreaInsets.top > 0 }) {
                return [notched]
            }
            return [NSScreen.main ?? all[0]]
        }
    }

    private func updatePanelFrames(expanded: Bool) {
        collapseResizeWorkItem?.cancel()

        if expanded {
            // Expandir inmediatamente el NSPanel transparente para que la animación spring de SwiftUI no sufra clipping.
            applyFrames(expanded: true)
        } else {
            // Esperar a que termine la animación spring de colapso antes de reducir el NSPanel.
            let work = DispatchWorkItem { [weak self] in
                guard let self, !self.viewModel.isExpanded else { return }
                self.applyFrames(expanded: false)
            }
            collapseResizeWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.36, execute: work)
        }
    }

    private func applyFrames(expanded: Bool) {
        for screen in NSScreen.screens {
            guard let displayID = screenID(for: screen),
                  let panel = panels[displayID],
                  let metrics = metricsByScreen[displayID] else { continue }

            let targetFrame = metrics.panelFrame(
                for: screen,
                isExpanded: expanded,
                hasActiveWings: viewModel.hasActiveWings
            )
            panel.setFrame(targetFrame, display: true)
        }
    }

    // MARK: - Interacción Hover & Drag
    private func handleMouseEntered() {
        viewModel.isHovering = true
        hoverWorkItem?.cancel()

        let work = DispatchWorkItem { [weak self] in
            guard let self, self.viewModel.isHovering else { return }
            self.viewModel.setExpanded(true)
        }
        hoverWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + viewModel.hoverDelay, execute: work)
    }

    private func handleMouseExited() {
        viewModel.isHovering = false
        hoverWorkItem?.cancel()
        viewModel.collapseIfAllowed()
    }

    private func handleDragEntered() {
        hoverWorkItem?.cancel()
        viewModel.isDragTargeted = true
        if viewModel.isModuleEnabled(.shelf) {
            viewModel.activeModule = .shelf
        }
        viewModel.setExpanded(true)
    }

    private func handleDragExited() {
        viewModel.isDragTargeted = false
        viewModel.collapseIfAllowed()
    }

    private func handleFilesDropped(_ urls: [URL]) {
        viewModel.isDragTargeted = false
        if viewModel.isModuleEnabled(.shelf) {
            viewModel.shelfManager.addFiles(urls: urls)
            viewModel.activeModule = .shelf
            viewModel.setExpanded(true)
        }
    }

    private func screenID(for screen: NSScreen) -> CGDirectDisplayID? {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}
