# Agents.md — Instrucciones para Agentes de IA

Este repositorio contiene **SmartNotch**, una aplicación nativa para macOS 14.0+ (Swift, SwiftUI + AppKit) que convierte el notch de MacBook (o el borde superior central en monitores externos) en una Isla Dinámica interactiva.

## 1. Arquitectura y Reglas Críticas

- **Ventana sin robo de foco (`NotchPanel`)**:
  - `SmartNotch/Core/NotchWindowController.swift` usa una subclase de `NSPanel` con `[.borderless, .nonactivatingPanel]`, `canBecomeKey = false` y `level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 1)`.
  - **No** cambiar `canBecomeKey` a `true` ni usar `NSWindow` estándar, o la isla robará foco a la aplicación activa del usuario.
- **Física de animación y hit-testing**:
  - Al expandir, el `NSPanel` transparente adopta inmediatamente el frame expandido antes de disparar `withAnimation(.spring(response: 0.35, dampingFraction: 0.78))` en SwiftUI (evita *clipping* del WindowServer).
  - Al colapsar, el `NSPanel` espera ~0.36 s antes de reducirse al área del notch para no bloquear clics en ventanas debajo cuando está colapsado.
- **Compatibilidad con Command Line Tools (sin `Xcode.app`)**:
  - En macOS con solo Command Line Tools instaladas, `libSwiftUIMacros.dylib` no está disponible, por lo que `@State` falla al compilar con `swift build`.
  - **Regla:** Usar `ObservableObject` + `@StateObject` / `@ObservedObject` o `TimelineView` en lugar de `@State` en vistas SwiftUI, de modo que `./build_app.sh` compile siempre tanto en `Xcode.app` como en Command Line Tools.
- **Concurrencia y AppleScript**:
  - Todo el estado de UI vive en `@MainActor`.
  - Las ejecuciones de `NSAppleScript` (Spotify / Apple Music) y descargas de carátulas deben ejecutarse fuera del hilo principal (`DispatchQueue.global` o `Task.detached`) y actualizar propiedades `@Published` en `@MainActor`.
  - Prohibido usar APIs privadas de `MediaRemote` (restringidas en macOS 15.4+).

## 2. Módulos y Estructura

- `SmartNotch/App/SmartNotchApp.swift`: Punto de entrada (`MenuBarExtra` + `Window("settings")`, `LSUIElement = true`).
- `SmartNotch/Core/`: Geometría del notch (`NotchGeometry.swift`), protocolos (`NotchModule.swift`), estado central (`NotchViewModel.swift`), controlador de paneles (`NotchWindowController.swift`).
- `SmartNotch/Managers/`: `MusicController.swift`, `ShelfManager.swift`, `CalendarManager.swift`, `TimerManager.swift`.
- `SmartNotch/Views/`: Vistas SwiftUI de la isla y preferencias.
- `SmartNotch/Resources/`: Ícono `AppIcon.icns`.

## 3. Flujo de Compilación y Verificación

Antes de dar por terminada cualquier modificación:
1. Ejecutar `./build_app.sh` y verificar exit code `0`.
2. Si se modifican archivos Swift o recursos, actualizar `SmartNotch.xcodeproj/project.pbxproj` y `Package.swift` si aplica.
3. Registrar los cambios relevantes en `Logs.md`.
4. Si se instala localmente: copiar `SmartNotch.app` a `/Applications/SmartNotch.app`, firmar con `SmartNotch/SmartNotch.entitlements` y relanzar.
