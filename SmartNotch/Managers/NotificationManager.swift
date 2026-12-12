import AppKit
import Foundation
import UserNotifications

/// Gestor central de notificaciones nativas de macOS (`UNUserNotificationCenter`).
@MainActor
final class NotificationManager: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published var isSystemNotificationsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isSystemNotificationsEnabled, forKey: Keys.systemNotificationsEnabled)
        }
    }

    private var hasConfiguredCenter = false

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
        sendSystemNotification: Bool = true
    ) {
        guard sendSystemNotification, isBundledApp, isSystemNotificationsEnabled else { return }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = message
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "smartnotch.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )

        UNUserNotificationCenter.current().add(request) { _ in }
    }

    func sendTestNotification() {
        Task {
            if isBundledApp && authorizationStatus == .notDetermined {
                _ = await requestAuthorizationIfNeeded()
            }
            notify(
                title: "Notificación de prueba",
                message: "Las notificaciones de SmartNotch en macOS están activas."
            )
        }
    }

    func openSystemNotificationSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") else {
            return
        }
        NSWorkspace.shared.open(url)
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
