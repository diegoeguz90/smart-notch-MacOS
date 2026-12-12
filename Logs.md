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

### 6. Migración de Barra de Menú a `NSPopover` AppKit Puro
- **Causa**: El uso de `@main struct SmartNotchApp: App` con `MenuBarExtra` y `Window` en SwiftPM puede provocar ventanas vacías centradas o desplazamientos verticales al cambiar el contenido.
- **Solución**: Se reemplazó por `SmartNotch/App/main.swift` + `AppDelegate` con `NSStatusItem` y `NSPopover` (`.transient`) respaldado por `NSHostingController` con `sizingOptions = [.preferredContentSize]`, integrando las preferencias directamente en `SettingsView.swift` con estilo compacto de popover nativo, manteniendo intacta la UI y geometría original del notch.
- **Resultado**: `./build_app.sh` y `codesign --verify --deep --strict` exitosos; actualizado en `/Applications/SmartNotch.app` y relanzado.

### 7. Soporte de YouTube y Navegadores en `MusicController`
- **Causa**: `MusicController.swift` solo escuchaba Apple Music y Spotify.
- **Solución**: Se añadió detección periódica (2.5 s, en segundo plano vía `NSAppleScript` sin usar APIs privadas de `MediaRemote`) para pestañas de YouTube / YouTube Music en Safari, Google Chrome, Arc, Brave Browser y Microsoft Edge, descarga automática de miniatura (`i.ytimg.com`) y controles (`play/pause`, siguiente, anterior) por JavaScript si está habilitado o por teclas multimedia del sistema (`CGEvent`) como fallback.
- **Resultado**: Recompilado, verificado con `codesign`, instalado en `/Applications/SmartNotch.app` y relanzado.

### 8. Barra de Progreso Interactiva, Control de Volumen y Soporte Multi-Sitio
- **Soporte multi-sitio**: Se amplió `MusicController.swift` a `.web` con detección unificada para YouTube, YouTube Music, Spotify Web, Twitch, SoundCloud, Netflix, Prime Video, Disney+, Max, Vimeo, Kick y Apple Music Web en Safari, Chrome, Arc, Brave y Edge, incluyendo extracción de miniaturas (`i.ytimg.com` / `og:image`).
- **Progreso (seek) y Volumen**: Se añadieron `seek(to:)`, `setVolume(_:forceImmediate:)` y `toggleMute()` en `MusicController.swift` (para Spotify, Apple Music, multimedia web por JS o volumen del sistema como fallback), junto con barras interactivas de progreso y volumen en `MediaPlayerView.swift`.
- **Resultado**: `./build_app.sh` y `codesign --verify --deep --strict` exitosos; actualizado en `/Applications/SmartNotch.app` y relanzado.

---

## 2026-12-12 — Módulo de Portapapeles Integrado

### 9. Historial de Portapapeles (Texto e Imágenes)
- **`ClipboardManager.swift`**: Monitoreo de `NSPasteboard.general` cada `0.5 s` con soporte para texto plano e imágenes (`.png`, `.tiff`, `NSImage`, y archivos de imagen), deduplicación automática, copia de vuelta al portapapeles con un clic, persistencia local en `Application Support/SmartNotch/ClipboardHistory` y límite configurable (`maxItems`, por defecto `5`, rango `1...50`).
- **`ClipboardView.swift`**: Nueva pestaña **Portapapeles** en la isla (sin `@State` para compatibilidad con Command Line Tools) con vista previa de texto/miniatura de imagen, feedback visual al copiar (`Copiado`), eliminación individual y botón `Vaciar`.
- **Integración**: Registrado en `NotchModuleID` (`.clipboard`), `NotchViewModel` (con migración automática de módulos habilitados), `NotchContainerView`, `NotchGeometry` (`defaultExpandedSize` ampliado a `524×202` para acomodar 5 pestañas), `SettingsView` (`Stepper` de memoria del portapapeles) y `SmartNotch.xcodeproj/project.pbxproj`.
- **Resultado**: `./build_app.sh` exitoso (exit code 0).

---

## 2026-12-12 — Módulo de Monitor del Sistema

### 10. Monitor de CPU, RAM/Swap, SSD, Temperatura y Alertas
- **`SystemMonitorManager.swift`**: Muestreo periódico cada `2.0 s` en cola de fondo (`SystemSampler`) usando Mach (`host_processor_info`, `host_statistics64`), `sysctlbyname("vm.swapusage")`, `URLResourceValues` para SSD raíz `/` y sensores térmicos vía `IOHIDEventSystemClient` (`IOKit`) junto con `ProcessInfo.processInfo.thermalState`.
- **Alertas de excesos**: Evaluación con muestras consecutivas y *cooldown* de `120 s` por métrica para evitar spam, con efectos de sonido (`NSSound` `"Sosumi"`/`"Basso"`), notificaciones nativas (`UNUserNotificationCenter`) e indicador visual en el ala lateral del notch colapsado. Umbrales y canales configurables y persistidos en `UserDefaults`.
- **`SystemMonitorView.swift`**: Pestaña **Monitor** con tarjetas simples de CPU (incluye *sparkline*), RAM + Swap, SSD, pill de temperatura/estado térmico y panel integrado de configuración de umbrales y prueba de alerta (sin `@State` para compatibilidad con Command Line Tools).
- **Integración**: Registrado en `NotchModuleID` (`.system`), `NotchViewModel` (con migración automática `smartnotch.systemModuleMigrated`), `NotchContainerView`, `NotchGeometry` (`defaultExpandedSize` ampliado a `572×206` para 6 pestañas), `Package.swift` (`UserNotifications`, `IOKit`) y `SmartNotch.xcodeproj/project.pbxproj`.
- **Resultado**: `./build_app.sh` exitoso (exit code 0).

---

## 2026-12-12 — Sistema de Notificaciones Dual

### 11. Notificaciones Nativas de macOS (`UNUserNotificationCenter`)
- **`NotificationManager.swift`**: Singleton `@MainActor` y `UNUserNotificationCenterDelegate` con guarda `isBundledApp`, solicitud de permisos `[.alert, .sound, .badge]`, presentación en primer plano (`[.banner, .list, .sound]`), preferencia persistida (`smartnotch.systemNotificationsEnabled`), botón de prueba y acceso directo a Ajustes del Sistema (sin banners ni historial in-app).
- **`SettingsView.swift`**: Sección compacta de notificaciones de macOS (interruptor, botón `Test` y enlace a Ajustes si el permiso fue denegado).
- **Integración de eventos**: `SmartNotchApp.swift` (`NotificationManager.shared.configure()`), `TimerManager.swift` (notificación al finalizar el temporizador) y `SystemMonitorManager.swift` (unificado sobre `NotificationManager.shared` para alertas y prueba del monitor).
- **Empaquetado y proyecto**: Añadido `NSUserNotificationAlertStyle = banner` en `SmartNotch/Info.plist`, sincronización de `/Applications/SmartNotch.app` con `ditto` y `lsregister` en `build_app.sh`, actualización de `SmartNotch.xcodeproj/project.pbxproj` y `NotificationManagerTests.swift` en `Tests/SmartNotchTests/`.
- **Resultado**: `./build_app.sh` exitoso (exit code 0) y `/Applications/SmartNotch.app` actualizado. (`swift test` requiere `Xcode.app` porque Command Line Tools no incluye `XCTest`).

---

## 2026-12-12 — Fix de Estado Play/Pause en YouTube Shorts

### 12. Selección Precisa del `<video>` Activo en `MusicController`
- **Causa**: En YouTube Shorts existen múltiples `<video>` precargados en el DOM; `document.querySelector('video,audio')` tomaba el primero en orden del DOM en lugar del Short activo/visible, provocando que `isPlaying` y la animación del ecualizador quedaran invertidos respecto al estado real.
- **Solución**: Se añadió `pickActiveMediaJS` en `MusicController.swift`, que prioriza `ytd-reel-video-renderer[is-active] video` / `#shorts-player video` y, en su defecto, puntúa los elementos `<video,audio>` por reproducción activa, visibilidad en el viewport y duración válida. Aplicado en inspección, `playPause`, `previous`, `seek` y `setVolume`.
- **Resultado**: `./build_app.sh` y `codesign --verify --deep --strict` exitosos; `/Applications/SmartNotch.app` actualizado y relanzado.

---

## 2026-12-12 — Enfoque Exclusivo en Apple Music y Spotify (Sin Navegadores)

### 13. Retiro de Soporte Web en `MusicController` para Distribución Limpia
- **Motivo**: El control y lectura de estado en navegadores (Safari, Chrome, Arc, Brave, Edge) mediante `NSAppleScript` exige que el usuario habilite manualmente *"Permitir JavaScript de eventos Apple"* en opciones de desarrollador, provocando falsos estados de reproducción y fallos en Play/Pause en instalaciones estándar.
- **Solución**:
  - `MusicController.swift`: Eliminado todo el soporte, *polling* y scripts de navegadores (`.web`, `SupportedBrowser`, `WebMediaSite`, `sendSystemMediaKey`), manteniendo exclusivamente **Apple Music** y **Spotify** vía `DistributedNotificationCenter` + `NSAppleScript`, junto con un observador ligero de cierre de app (`startAppWatcher`) y resincronización de respaldo.
  - `MediaPlayerView.swift`: Eliminadas las referencias visuales y mensajes de reproducción en navegador.
- **Resultado**: `./build_app.sh` y `codesign --verify --deep --strict` exitosos; `/Applications/SmartNotch.app` actualizado y relanzado.
