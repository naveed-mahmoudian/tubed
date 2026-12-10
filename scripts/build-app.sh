#!/bin/zsh
# Builds a universal (Apple Silicon + Intel) Tubed.app into ./build and zips it.
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT=$PWD
BUILD="$ROOT/build"
APP="$BUILD/Tubed.app"

echo "→ Compiling (arm64 + x86_64, release)…"
swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Tubed"

echo "→ Assembling $APP…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# SwiftPM records the deployment target as the SDK version. Stamp the real SDK so
# macOS 26+ gives the app the current system look (Liquid Glass) instead of a
# compatibility mode. The minimum stays macOS 15.0.
SDK_VERSION="$(xcrun --show-sdk-version)"
vtool -set-build-version macos 15.0 "$SDK_VERSION" -replace -output "$APP/Contents/MacOS/Tubed" "$BIN" 2>/dev/null
cp Resources/Info.plist "$APP/Contents/Info.plist"

if [[ ! -f Resources/AppIcon.icns ]]; then
  echo "→ Rendering app icon…"
  ICONSET="$BUILD/AppIcon.iconset"
  rm -rf "$ICONSET"
  swift scripts/make-icon.swift "$ICONSET"
  iconutil -c icns "$ICONSET" -o Resources/AppIcon.icns
  rm -rf "$ICONSET"
fi
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

echo "→ Signing (ad-hoc)…"
codesign --force --deep --sign - "$APP"

echo "→ Zipping…"
rm -f "$BUILD/Tubed.zip"
ditto -c -k --keepParent "$APP" "$BUILD/Tubed.zip"

echo "✓ Built $APP"
lipo -info "$APP/Contents/MacOS/Tubed"
du -sh "$APP" | awk '{print "  size: " $1}'
