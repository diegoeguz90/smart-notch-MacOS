---
name: swiftpm-macos-app-bundle
description: Compilar, empaquetar (.app), generar ícono .icns y firmar ad-hoc una app SwiftUI + AppKit en macOS usando SwiftPM y Command Line Tools sin requerir Xcode.app.
---

# Empaquetado `.app` con SwiftPM en macOS (sin Xcode.app)

## Problema común con Command Line Tools
En entornos donde solo están instaladas las Command Line Tools (sin `Xcode.app`), `swift build` puede fallar si las vistas usan la macro `@State` de SwiftUI (`SwiftUIMacros.StateMacro`), porque `libSwiftUIMacros.dylib` no se distribuye en CLT.

**Solución:** Usar `ObservableObject` + `@StateObject` / `@ObservedObject` o `TimelineView` en lugar de `@State`.

## Flujo de empaquetado (`build_app.sh`)
1. Compilar binario release:
   ```bash
   swift build -c release
   ```
2. Crear estructura `.app`:
   ```bash
   mkdir -p SmartNotch.app/Contents/MacOS SmartNotch.app/Contents/Resources
   cp .build/release/SmartNotch SmartNotch.app/Contents/MacOS/
   cp SmartNotch/Info.plist SmartNotch.app/Contents/Info.plist
   cp SmartNotch/Resources/AppIcon.icns SmartNotch.app/Contents/Resources/
   ```
3. Firmar con entitlements:
   ```bash
   codesign --force --deep --sign - --entitlements SmartNotch/SmartNotch.entitlements SmartNotch.app
   ```

## Generación de `AppIcon.icns`
Generar un PNG de 1024×1024, crear el `.iconset` con `sips -z` (16, 32, 128, 256, 512 y sus `@2x`) y empaquetar con:
```bash
iconutil -c icns AppIcon.iconset -o AppIcon.icns
```
Registrar `<key>CFBundleIconFile</key><string>AppIcon</string>` en `Info.plist`.
