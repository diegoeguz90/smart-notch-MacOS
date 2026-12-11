---
name: macos-notch-panel
description: Crear ventanas flotantes tipo Dynamic Island sobre el notch o barra de menú en macOS usando NSPanel sin robar foco, detección automática de NSScreen y animaciones spring fluidas.
---

# macOS Notch Panel (`NSPanel` + SwiftUI)

## Cuándo usar este skill
Cuando necesites construir una interfaz flotante en la parte superior de la pantalla (alrededor del notch de MacBook o como píldora centrada en monitores externos) que:
- No robe foco a la app activa.
- Se muestre sobre la barra de menú y en todos los Spaces / Full Screen.
- Responda a hover (`NSTrackingArea`) y Drag & Drop (`NSDraggingDestination`).

## Patrón de Implementación

### 1. Subclase `NSPanel` sin foco
```swift
final class NotchPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        hidesOnDeactivate = false
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
```

### 2. Cálculo exacto del Notch físico
```swift
let hasNotch = screen.safeAreaInsets.top > 0
let notchWidth: CGFloat
if hasNotch,
   let left = screen.auxiliaryTopLeftArea,
   let right = screen.auxiliaryTopRightArea {
    notchWidth = max(80, right.minX - left.maxX)
} else {
    notchWidth = 188 // Píldora en monitor externo
}
```

### 3. Evitar *clipping* y bloqueo de clics al animar
- **Al expandir**: cambiar `panel.setFrame(expandedFrame, display: true)` **inmediatamente** antes de `withAnimation(.spring(response: 0.35, dampingFraction: 0.78))`.
- **Al colapsar**: ejecutar primero la animación spring en SwiftUI y retrasar `panel.setFrame(collapsedFrame, display: true)` ~0.36 s para que la ventana colapsada no bloquee clics debajo.

### 4. Multi-monitor
Suscribirse a `NSApplication.didChangeScreenParametersNotification` para recalcular métricas y reposicionar paneles al conectar o desconectar pantallas.
