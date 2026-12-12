import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let viewModel = NotchViewModel()
    private var windowController: NotchWindowController?
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Mantener la app como agente de barra de menú (sin ícono en el Dock ni ventanas vacías).
        NSApp.setActivationPolicy(.accessory)
        NotificationManager.shared.configure()
        windowController = NotchWindowController(viewModel: viewModel)
        setupStatusItemAndPopover()
    }

    func applicationWillTerminate(_ notification: Notification) {
        viewModel.shelfManager.clearAll()
    }

    private func setupStatusItemAndPopover() {
        let hostingController = NSHostingController(rootView: SettingsView(viewModel: viewModel))
        hostingController.sizingOptions = [.preferredContentSize]

        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = hostingController
        self.popover = popover

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            let image = NSImage(
                systemSymbolName: "inset.filled.tophalf.rectangle",
                accessibilityDescription: "SmartNotch"
            )
            image?.isTemplate = true
            button.image = image
            button.action = #selector(togglePopover(_:))
            button.target = self
        }
        self.statusItem = item
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let popover, let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
}
