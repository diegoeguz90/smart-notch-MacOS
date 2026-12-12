import Combine
import Foundation
import ServiceManagement
import SwiftUI

/// Estado central de la Isla Dinámica, coordinación de módulos y preferencias persistentes.
@MainActor
final class NotchViewModel: ObservableObject {
    // MARK: - Estado de la Isla
    @Published var isExpanded: Bool = false
    @Published var isPinned: Bool = false
    @Published var isHovering: Bool = false
    @Published var isDragTargeted: Bool = false
    @Published var activeModule: NotchModuleID = .music

    // MARK: - Módulos
    let musicController = MusicController()
    let shelfManager = ShelfManager()
    let clipboardManager = ClipboardManager()
    let calendarManager = CalendarManager()
    let timerManager = TimerManager()
    let systemMonitor = SystemMonitorManager()

    // MARK: - Preferencias persistentes
    @Published var enabledModules: Set<NotchModuleID> {
        didSet { saveEnabledModules() }
    }

    @Published var screenDisplayMode: ScreenDisplayMode {
        didSet {
            UserDefaults.standard.set(screenDisplayMode.rawValue, forKey: Keys.screenDisplayMode)
            onScreenModeChanged?()
        }
    }

    /// Retardo en segundos antes de expandir al hacer hover (evita aperturas accidentales).
    @Published var hoverDelay: Double {
        didSet { UserDefaults.standard.set(hoverDelay, forKey: Keys.hoverDelay) }
    }

    @Published var launchAtLogin: Bool = false

    /// Callback para notificar al `NotchWindowController` cuando cambia la selección de pantalla.
    var onScreenModeChanged: (() -> Void)?
    /// Callback para notificar cambios de expansión/colapso al controlador de ventana.
    var onExpansionChanged: ((Bool) -> Void)?

    private var cancellables = Set<AnyCancellable>()

    private enum Keys {
        static let enabledModules = "smartnotch.enabledModules"
        static let clipboardMigrated = "smartnotch.clipboardModuleMigrated"
        static let systemMigrated = "smartnotch.systemModuleMigrated"
        static let screenDisplayMode = "smartnotch.screenDisplayMode"
        static let hoverDelay = "smartnotch.hoverDelay"
    }

    init() {
        if let rawModules = UserDefaults.standard.array(forKey: Keys.enabledModules) as? [String] {
            var decoded = Set(rawModules.compactMap(NotchModuleID.init(rawValue:)))
            if !UserDefaults.standard.bool(forKey: Keys.clipboardMigrated) {
                decoded.insert(.clipboard)
                UserDefaults.standard.set(true, forKey: Keys.clipboardMigrated)
            }
            if !UserDefaults.standard.bool(forKey: Keys.systemMigrated) {
                decoded.insert(.system)
                UserDefaults.standard.set(true, forKey: Keys.systemMigrated)
            }
            self.enabledModules = decoded.isEmpty ? Set(NotchModuleID.allCases) : decoded
        } else {
            self.enabledModules = Set(NotchModuleID.allCases)
            UserDefaults.standard.set(true, forKey: Keys.clipboardMigrated)
            UserDefaults.standard.set(true, forKey: Keys.systemMigrated)
        }

        if let rawMode = UserDefaults.standard.string(forKey: Keys.screenDisplayMode),
           let mode = ScreenDisplayMode(rawValue: rawMode) {
            self.screenDisplayMode = mode
        } else {
            self.screenDisplayMode = .notchScreen
        }

        let storedDelay = UserDefaults.standard.double(forKey: Keys.hoverDelay)
        self.hoverDelay = storedDelay > 0 ? storedDelay : 0.18

        self.launchAtLogin = (SMAppService.mainApp.status == .enabled)

        setupBindings()
    }

    private func setupBindings() {
        // Reenvía cambios de los managers para actualizar indicadores colapsados en tiempo real.
        musicController.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        timerManager.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        shelfManager.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        clipboardManager.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        calendarManager.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        systemMonitor.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        // Si el timer finaliza, expandir brevemente para mostrar la alerta visual.
        timerManager.onTimerCompleted = { [weak self] in
            guard let self, self.isModuleEnabled(.timer) else { return }
            self.activeModule = .timer
            self.setExpanded(true)
        }
    }

    // MARK: - Módulos habilitados
    var visibleModules: [NotchModuleID] {
        NotchModuleID.allCases.filter { enabledModules.contains($0) }
    }

    func isModuleEnabled(_ module: NotchModuleID) -> Bool {
        enabledModules.contains(module)
    }

    func setModule(_ module: NotchModuleID, enabled: Bool) {
        if enabled {
            enabledModules.insert(module)
        } else if enabledModules.count > 1 {
            enabledModules.remove(module)
            if activeModule == module, let fallback = visibleModules.first {
                activeModule = fallback
            }
        }
    }

    /// Indica si hay contenido vivo para mostrar en los extremos laterales cuando está colapsado.
    var hasActiveWings: Bool {
        let musicWing = isModuleEnabled(.music) && musicController.hasTrack
        let timerWing = isModuleEnabled(.timer) && (timerManager.isRunning || timerManager.isFinished)
        let shelfWing = isModuleEnabled(.shelf) && !shelfManager.items.isEmpty
        let systemWing = isModuleEnabled(.system) && systemMonitor.hasActiveAlert
        return musicWing || timerWing || shelfWing || systemWing
    }

    // MARK: - Acciones de expansión
    func setExpanded(_ expanded: Bool) {
        if expanded {
            if !visibleModules.contains(activeModule), let first = visibleModules.first {
                activeModule = first
            }
        }
        guard isExpanded != expanded else { return }
        onExpansionChanged?(expanded)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.78)) {
            isExpanded = expanded
        }
    }

    func collapseIfAllowed() {
        guard !isPinned, !isHovering, !isDragTargeted else { return }
        setExpanded(false)
    }

    func togglePin() {
        isPinned.toggle()
        if isPinned {
            setExpanded(true)
        } else if !isHovering && !isDragTargeted {
            setExpanded(false)
        }
    }

    func selectModule(_ module: NotchModuleID) {
        guard isModuleEnabled(module) else { return }
        withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
            activeModule = module
        }
    }

    // MARK: - Launch at Login
    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        } catch {
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        }
    }

    private func saveEnabledModules() {
        UserDefaults.standard.set(enabledModules.map(\.rawValue), forKey: Keys.enabledModules)
    }
}
