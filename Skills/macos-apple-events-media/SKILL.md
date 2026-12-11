---
name: macos-apple-events-media
description: Integrar Apple Music y Spotify en macOS 14+ y 15.4+ sin usar APIs privadas de MediaRemote, combinando DistributedNotificationCenter, NSAppleScript asíncrono y NSWorkspace.
---

# Control Nativo de Música en macOS (Apple Music & Spotify)

## Contexto
En macOS 15.4+, las APIs privadas de `MediaRemote` están restringidas para apps sin entitlements especiales. La alternativa pública y estable para apps de escritorio es combinar:
1. `DistributedNotificationCenter` para detectar cambios de pista/estado en tiempo real sin polling.
2. `NSAppleScript` ejecutado fuera del hilo principal para controles (`playpause`, `next track`, `previous track`) y metadatos completos (`player position`, `artwork url` / `raw data of artwork 1`).

## Notificaciones clave
- **Apple Music**: `com.apple.Music.playerInfo`
- **Spotify**: `com.spotify.client.PlaybackStateChanged`

## Requisitos de `Info.plist` y Entitlements
- `NSAppleEventsUsageDescription`: descripción obligatoria para que macOS muestre el diálogo de Automatización.
- `com.apple.security.automation.apple-events = true` en entitlements (si se usa Sandbox, o desactivar Sandbox para distribución directa).

## Traer la app al frente (incluso minimizada)
```swift
if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
    let config = NSWorkspace.OpenConfiguration()
    config.activates = true
    NSWorkspace.shared.openApplication(at: appURL, configuration: config)
}
```
Esto restaura la ventana si estaba minimizada y la enfoca en el Space activo.
