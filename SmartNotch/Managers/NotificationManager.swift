import AppKit
import Foundation
import SwiftUI
import UserNotifications

enum AppNotificationKind: String, Sendable {
    case success
    case info
    case warning
    case error

    var systemImage: String {
        switch self {
        case .success:
            return "checkmark.circle.fill"
        case .info:
            return "info.circle.fill"
        case .warning:
            return "exclamationmark.triangle.fill"
        case .error:
            return "xmark.octagon.fill"
        }
    }

    var accentColor: Color {
        switch self {
        case .success:
            return .green
        case .info:
            return .accentColor
        case .warning:
            return .orange
        case .error:
            return .red
        }
    }
}

struct AppNotificationItem: Identifiable, Equatable, Sendable {
    let id: UUID
    let title: String
    let message: String
    let kind: AppNotificationKind
    let timestamp: Date

    init(
        id: UUID = UUID(),
        title: String,
        message: String,
        kind: AppNotificationKind,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.message = message
        self.kind = kind
        self.timestamp = timestamp
    }
}

/// Gestor central de notificaciones duales: banners toast in-app + UNUserNotificationCenter.
@MainActor
final class NotificationManager: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    @Published private(set) var currentToast: AppNotificationItem?
    @Published private(set) var recentNotifications: [AppNotificationItem] = []
    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published var isSystemNotificationsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isSystemNotificationsEnabled, forKey: Keys.systemNotificationsEnabled)
        }
    }

    private var dismissTask: Task<Void, Never>?
    private var hasConfiguredCenter = false
    private let maxHistoryCount = 20

    private enum Keys {
        static let systemNotificationsEnabled = "smartnotch.systemNotificationsEnabled"
    }

    private override init() {
        if UserDefaults.standard.object(forKey: Keys.systemNotificationsEnabled) != nil {
            self.isSystemNotificationsEnabled = UserDefaults.standard.bool(forKey: Keys.systemNotificationsEnabled)
        } else {
            self.isSystemNotificationsEnabled = true
        }
        super.init()
    }

    /// Evita inicializar `UNUserNotificationCenter` fuera de un bundle `.app` (ej. `swift test`).
    var isBundledApp: Bool {
        Bundle.main.bundleIdentifier != nil && Bundle.main.bundleURL.pathExtension == "app"
    }

    func configure() {
        guard isBundledApp, !hasConfiguredCenter else { return }
        hasConfiguredCenter = true

        let center = UNUserNotificationCenter.current()
        center.delegate = self

        Task {
            await refreshAuthorizationStatus()
            if authorizationStatus == .notDetermined {
                _ = await requestAuthorizationIfNeeded()
            }
        }
    }

    func refreshAuthorizationStatus() async {
        guard isBundledApp else { return }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorizationStatus = settings.authorizationStatus
    }

    @discardableResult
    func requestAuthorizationIfNeeded() async -> Bool {
        guard isBundledApp else { return false }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        authorizationStatus = settings.authorizationStatus

        switch settings.authorizationStatus {
        case .authorized, .provisional:
            return true
        case .notDetermined:
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
                await refreshAuthorizationStatus()
                return granted
            } catch {
                await refreshAuthorizationStatus()
                return false
            }
        case .denied:
            return false
        @unknown default:
            return false
        }
    }

    func notify(
        title: String,
        message: String,
        kind: AppNotificationKind = .info,
        sendSystemNotification: Bool = true,
        autoDismissAfter: TimeInterval = 4.0
    ) {
        let item = AppNotificationItem(title: title, message: message, kind: kind)

        withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
            currentToast = item
        }

        recentNotifications.insert(item, at: 0)
        if recentNotifications.count > maxHistoryCount {
            recentNotifications.removeLast(recentNotifications.count - maxHistoryCount)
        }

        dismissTask?.cancel()
        if autoDismissAfter > 0 {
            let toastID = item.id
            dismissTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(autoDismissAfter * 1_000_000_000))
                guard !Task.isCancelled else { return }
                self?.dismissToast(matching: toastID)
            }
        }

        guard sendSystemNotification, isBundledApp, isSystemNotificationsEnabled else { return }
        postSystemNotification(for: item)
    }

    func dismissToast() {
        dismissTask?.cancel()
        dismissTask = nil
        withAnimation(.easeInOut(duration: 0.2)) {
            currentToast = nil
        }
    }

    func clearHistory() {
        recentNotifications.removeAll()
    }

    func sendTestNotification() {
        Task {
            if isBundledApp && authorizationStatus == .notDetermined {
                _ = await requestAuthorizationIfNeeded()
            }
            notify(
                title: "Notificación de prueba",
                message: "El sistema de notificaciones de SmartNotch está activo.",
                kind: .info,
                sendSystemNotification: true
            )
        }
    }

    func openSystemNotificationSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    private func dismissToast(matching id: UUID) {
        guard currentToast?.id == id else { return }
        dismissToast()
    }

    private func postSystemNotification(for item: AppNotificationItem) {
        let content = UNMutableNotificationContent()
        content.title = item.title
        content.body = item.message
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "smartnotch.\(item.id.uuidString)",
            content: content,
            trigger: nil
        )

        UNUserNotificationCenter.current().add(request) { _ in }
    }

    // MARK: - UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        Task { @MainActor in
            if self.isSystemNotificationsEnabled {
                completionHandler([.banner, .list, .sound])
            } else {
                completionHandler([])
            }
        }
    }
}
