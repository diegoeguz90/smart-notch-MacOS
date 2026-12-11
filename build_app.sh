#!/usr/bin/env bash
set -euo pipefail

APP_NAME="SmartNotch"
BUILD_DIR=".build/release"
APP_BUNDLE="${APP_NAME}.app"

echo "🔨 Compilando ${APP_NAME} en modo release..."
swift build -c release

echo "📦 Empaquetando ${APP_BUNDLE}..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${APP_BUNDLE}/Contents/Resources"

cp "${BUILD_DIR}/${APP_NAME}" "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"
cp "SmartNotch/Info.plist" "${APP_BUNDLE}/Contents/Info.plist"
cp "SmartNotch/Resources/AppIcon.icns" "${APP_BUNDLE}/Contents/Resources/AppIcon.icns"
chmod +x "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"

echo "✍️  Firmando (ad-hoc) con entitlements..."
codesign --force --deep --sign - \
  --entitlements "SmartNotch/SmartNotch.entitlements" \
  "${APP_BUNDLE}"

echo "✅ Listo: ${APP_BUNDLE}"
echo "   Puedes ejecutarla con: open ${APP_BUNDLE}"
