import XCTest
@testable import SmartNotch

final class NotificationManagerTests: XCTestCase {
    @MainActor
    func testNotificationManagerOutsideBundleIsSafe() {
        let manager = NotificationManager.shared
        XCTAssertFalse(manager.isBundledApp)

        // No debe lanzar excepción ni intentar usar UNUserNotificationCenter fuera de un .app
        manager.configure()
        manager.notify(title: "Prueba", message: "Mensaje de prueba")
    }
}
