# Permisos, Entitlements y Distribución

## Claves en `SmartNotch/Info.plist`

| Clave | Propósito |
| --- | --- |
| `LSUIElement = true` | Ejecuta la app como agente de barra de menú sin ícono en el Dock. |
| `LSMinimumSystemVersion = 14.0` | Requiere macOS Sonoma 14.0 o superior. |
| `CFBundleIconFile = AppIcon` | Referencia a `Contents/Resources/AppIcon.icns`. |
| `NSAppleEventsUsageDescription` | Solicitud de permiso de Automatización para controlar Apple Music y Spotify. |
| `NSCalendarsFullAccessUsageDescription` | Acceso completo a eventos del calendario en macOS 14+ (`EventKit`). |
| `NSCalendarsUsageDescription` | Compatibilidad descriptiva para acceso a Calendario. |

## Entitlements (`SmartNotch/SmartNotch.entitlements`)

- `com.apple.security.app-sandbox = false`: Permite comunicación directa vía AppleScript con Spotify/Music y gestión de archivos temporales de la bandeja sin restricciones de contenedor.
- `com.apple.security.personal-information.calendars = true`: Habilita lectura de `EKEventStore`.
- `com.apple.security.automation.apple-events = true`: Habilita envío de Apple Events.

## Notas de Firma

- **Uso local**: `./build_app.sh` firma ad-hoc (`codesign --sign -`). Si se recompila el binario, macOS puede requerir re-autorizar permisos TCC si cambia el hash del binario.
- **Distribución pública**: Firmar con certificado `Developer ID Application` desde Xcode o `codesign` y notarizar con `xcrun notarytool`.
