# Logs.md — Registro de Agentes

Registro cronológico de implementación, decisiones técnicas y compilaciones realizadas por agentes de IA en **SmartNotch**.

---

## 2026-12-11 — Sesión Inicial: Arquitectura, Módulos, Compilación e Instalación

### 1. Diseño e Implementación Base
- **Núcleo AppKit + SwiftUI**:
  - `NotchWindowController.swift`: Implementación de `NotchPanel` (`NSPanel` `.borderless` + `.nonactivatingPanel`, nivel `mainMenuWindow + 1`), `NotchTrackingContainerView` (`NSTrackingArea` + `NSDraggingDestination`), soporte multi-monitor con `didChangeScreenParametersNotification` y atajos `⌘⇧I` / `Esc`.
  - `NotchGeometry.swift`: Cálculo exacto de dimensiones con `NSScreen.safeAreaInsets.top`, `auxiliaryTopLeftArea` y `auxiliaryTopRightArea`, con fallback de píldora centrada en monitores externos.
  - `NotchViewModel.swift` y `NotchModule.swift`: Estado colapsado/expandido, sensibilidad de hover configurable, `SMAppService.mainApp`.
- **Módulos Inteligentes**:
  - `MusicController.swift`: Spotify y Apple Music vía `DistributedNotificationCenter` + `NSAppleScript`.
  - `ShelfManager.swift`: Bandeja temporal con miniaturas vía `QuickLookThumbnailing` y drag-out (`NSItemProvider`).
  - `CalendarManager.swift`: Próximo evento del día con `EventKit` y detección de enlaces de reunión.
  - `TimerManager.swift`: Temporizador rápido con presets, indicador en ala lateral y alerta sonora/visual.
- **Proyecto y Empaquetado**:
  - Generados `Package.swift`, `SmartNotch.xcodeproj/project.pbxproj`, `build_app.sh`, `Info.plist`, `SmartNotch.entitlements` y `README.md`.

### 2. Resolución de Build con Command Line Tools
- **Hallazgo**: `swift build` falló inicialmente por ausencia de `libSwiftUIMacros.dylib` (`SwiftUIMacros.StateMacro`) en `/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/` (sin `Xcode.app` instalada).
- **Solución**: Reemplazo de `@State` en `NotchContainerView.swift` (`TimelineView`) y `ShelfView.swift` (`HoverTracker: ObservableObject` con `@StateObject`).
- **Resultado**: `./build_app.sh` compiló exitosamente en release (22.74 s), empaquetó `SmartNotch.app` con firma ad-hoc e instaló en `/Applications/SmartNotch.app` (PID 8755).

### 3. Mejoras UX e Ícono Propio
- **Click-to-open en Música**: Se añadió `openActivePlayerApp()` en `MusicController.swift` (`NSWorkspace.shared.openApplication`) y gestos `onTapGesture` en carátula y metadatos de `MediaPlayerView.swift` para traer al frente Spotify o Apple Music (incluso minimizados) sin interferir con los controles.
- **Ícono de aplicación**: Generación de `SmartNotch/Resources/AppIcon.icns` (16x16 a 512x512@2x vía `sips` + `iconutil`), registro de `CFBundleIconFile` en `Info.plist` y copia en `build_app.sh`.
- **Resultado**: Recompilación exitosa, actualización en `/Applications/SmartNotch.app` y relanzamiento (PID 9038).

### 4. Documentación, Skills y Enlace a GitHub
- Creación de `Agents.md`, `Logs.md`, carpeta `Skills/`, carpeta `Artefactos/` y `.gitignore`.
- Inicialización de repositorio Git y enlace al remoto `https://github.com/diegoeguz90/smart-notch-MacOS.git`.
- Adición de licencia abierta **MIT** (`LICENSE`).

### 5. Soporte de Drag & Drop desde Navegadores Web
- **Causa detectada**: `NotchTrackingContainerView` solo aceptaba `.fileURL`, por lo que al arrastrar imágenes desde Safari/Chrome/Arc (que envían `NSFilePromiseReceiver`, datos `.png`/`.tiff` o URLs `http`/`https`) el drop era rechazado.
- **Solución**: Se amplió `NotchWindowController.swift` para aceptar archivos/carpetas locales, promesas de archivo (`NSFilePromiseReceiver`), datos de imagen directos (`.png`/`.tiff`) y URLs remotas (descarga automática de imágenes web o `.webloc`).
- **Resultado**: Recompilado, instalado en `/Applications/SmartNotch.app` y relanzado (PID 4006).
