import XCTest
@testable import SmartNotch

final class NotificationManagerTests: XCTestCase {
    @MainActor
    func testNotificationManagerToastAndHistory() {
        let manager = NotificationManager.shared
        manager.clearHistory()
        manager.dismissToast()

        XCTAssertFalse(manager.isBundledApp)
        XCTAssertNil(manager.currentToast)
        XCTAssertTrue(manager.recentNotifications.isEmpty)

        manager.notify(
            title: "Alerta de prueba",
            message: "CPU elevada al 92%",
            kind: .warning,
            sendSystemNotification: false,
            autoDismissAfter: 0
        )

        XCTAssertEqual(manager.currentToast?.title, "Alerta de prueba")
        XCTAssertEqual(manager.currentToast?.message, "CPU elevada al 92%")
        XCTAssertEqual(manager.currentToast?.kind, .warning)
        XCTAssertEqual(manager.recentNotifications.count, 1)

        manager.dismissToast()
        XCTAssertNil(manager.currentToast)
        XCTAssertEqual(manager.recentNotifications.count, 1)

        for index in 1...25 {
            manager.notify(
                title: "Evento \(index)",
                message: "Detalle \(index)",
                kind: .info,
                sendSystemNotification: false,
                autoDismissAfter: 0
            )
        }

        XCTAssertEqual(manager.recentNotifications.count, 20)
        XCTAssertEqual(manager.recentNotifications.first?.title, "Evento 25")

        manager.clearHistory()
        manager.dismissToast()
        XCTAssertTrue(manager.recentNotifications.isEmpty)
        XCTAssertNil(manager.currentToast)
    }
}
