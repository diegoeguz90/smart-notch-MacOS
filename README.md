# SmartNotch

Aplicación nativa para macOS 14.0+ (Swift, SwiftUI + AppKit) que convierte el notch de tu MacBook —o el borde superior central en monitores externos— en una **Isla Dinámica** interactiva.

## Características

- **Ventana flotante sin robar foco (`NSPanel`)**: Subclase `NotchPanel` (`.borderless`, `.nonactivatingPanel`) por encima de la barra de menú (`CGWindowLevelForKey(.mainMenuWindow) + 1`), visible en todos los Spaces y junto a apps en pantalla completa.
- **Detección automática del Notch**: Calcula el ancho y alto exacto mediante `NSScreen.safeAreaInsets.top`, `auxiliaryTopLeftArea` y `auxiliaryTopRightArea`, actualizándose automáticamente ante cambios de pantalla (`didChangeScreenParametersNotification`).
- **Animación fluida y estética Seamless Black + Dark Glass**: Píldora `#000000` colapsada con mini-indicadores laterales y transición spring (`response: 0.35, dampingFraction: 0.78`) hacia dark glass (`.ultraThinMaterial`).
- **Módulos Inteligentes**:
  1. **Música**: Apple Music y Spotify mediante `DistributedNotificationCenter` + `NSAppleScript` (compatible con macOS 15.4+).
  2. **Bandeja Rápida (`Drag & Drop`)**: Arrastra archivos al notch para guardarlos temporalmente y arrástralos hacia otras apps.
  3. **Agenda (`EventKit`)**: Próximo evento/reunión del día, tiempo restante y botón directo para unirse si hay enlace.
  4. **Temporizador Rápido**: Presets (5, 15, 25, 45 min), indicador en el borde del notch y alerta visual al finalizar.
- **Barra de Menú (`MenuBarExtra`)**: Preferencias para activar/desactivar módulos, elegir pantalla, ajustar sensibilidad del hover, abrir al iniciar sesión (`SMAppService.mainApp`) y fijar/desfijar (`⌘⇧I`).

## Estructura del Proyecto

```text
smart-notch/
├── Package.swift
├── build_app.sh
├── SmartNotch.xcodeproj/
│   └── project.pbxproj
└── SmartNotch/
    ├── Info.plist
    ├── SmartNotch.entitlements
    ├── App/SmartNotchApp.swift
    ├── Core/
    │   ├── NotchGeometry.swift
    │   ├── NotchModule.swift
    │   ├── NotchViewModel.swift
    │   └── NotchWindowController.swift
    ├── Managers/
    │   ├── CalendarManager.swift
    │   ├── MusicController.swift
    │   ├── ShelfManager.swift
    │   └── TimerManager.swift
    └── Views/
        ├── CalendarView.swift
        ├── MediaPlayerView.swift
        ├── NotchContainerView.swift
        ├── SettingsView.swift
        ├── ShelfView.swift
        └── TimerView.swift
```

## Compilación y Firma

### Opción 1: Xcode
1. Abre `SmartNotch.xcodeproj` en Xcode 15 o superior.
2. Selecciona el target **SmartNotch** → **Signing & Capabilities**.
3. Elige tu **Team** de desarrollo (para firma con Developer ID o Apple Development) o usa *Sign to Run Locally*.
4. Compila y ejecuta con `⌘R`.

### Opción 2: Terminal (SwiftPM + empaquetado `.app`)
Si solo tienes las Command Line Tools de Xcode instaladas:

```bash
chmod +x build_app.sh
./build_app.sh
open SmartNotch.app
```

> **Nota sobre permisos:** Al usar el módulo de Música o Agenda por primera vez, macOS solicitará permiso de **Automatización** (Apple Music / Spotify) y **Calendario** (`NSCalendarsFullAccessUsageDescription` y `NSAppleEventsUsageDescription` incluidos en `Info.plist`).
