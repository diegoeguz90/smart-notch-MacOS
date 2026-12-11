import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let viewModel = NotchViewModel()
    private var windowController: NotchWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Mantener la app como agente de barra de menú (sin ícono en el Dock).
        NSApp.setActivationPolicy(.accessory)
        windowController = NotchWindowController(viewModel: viewModel)
    }

    func applicationWillTerminate(_ notification: Notification) {
        viewModel.shelfManager.clearAll()
    }
}

@main
struct SmartNotchApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        MenuBarExtra("SmartNotch", systemImage: "inset.filled.tophalf.rectangle") {
            Button(appDelegate.viewModel.isPinned ? "Desfijar Isla" : "Fijar Isla Abierta") {
                appDelegate.viewModel.togglePin()
            }
            .keyboardShortcut("i", modifiers: [.command, .shift])

            Divider()

            Button("Preferencias...") {
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "settings")
            }
            .keyboardShortcut(",", modifiers: .command)

            Divider()

            Button("Salir de SmartNotch") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        }

        Window("Preferencias de SmartNotch", id: "settings") {
            SettingsView(viewModel: appDelegate.viewModel)
        }
        .windowResizability(.contentSize)
    }
}
