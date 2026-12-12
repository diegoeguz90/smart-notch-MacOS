import Foundation

/// Identificador único de cada módulo inteligente dentro de la Isla Dinámica.
enum NotchModuleID: String, CaseIterable, Identifiable, Codable, Sendable {
    case music
    case shelf
    case clipboard
    case calendar
    case timer
    case system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .music: return "Música"
        case .shelf: return "Bandeja"
        case .clipboard: return "Portapapeles"
        case .calendar: return "Agenda"
        case .timer: return "Timer"
        case .system: return "Monitor"
        }
    }

    var systemImage: String {
        switch self {
        case .music: return "music.note"
        case .shelf: return "tray.and.arrow.down.fill"
        case .clipboard: return "doc.on.clipboard"
        case .calendar: return "calendar"
        case .timer: return "timer"
        case .system: return "cpu"
        }
    }
}

/// Modo de selección de pantalla para mostrar el notch.
enum ScreenDisplayMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case notchScreen
    case mainScreen
    case allScreens

    var id: String { rawValue }

    var title: String {
        switch self {
        case .notchScreen: return "Pantalla con Notch (o principal)"
        case .mainScreen: return "Solo pantalla principal"
        case .allScreens: return "Todas las pantallas"
        }
    }
}

/// Contrato base para módulos de Live Activity en la isla.
@MainActor
protocol NotchModule: AnyObject {
    var moduleID: NotchModuleID { get }
    var isEnabled: Bool { get set }
    var hasLiveActivity: Bool { get }
}
