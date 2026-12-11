#!/bin/zsh
# Builds Tubed.app into ./build, ad-hoc signs it and zips it.
#
# Usage: scripts/build-app.sh [universal|arm64|x86_64|all]
#   universal  (default) Apple Silicon + Intel in one app   → build/Tubed.app, build/Tubed.zip
#   arm64      Apple Silicon only (alias: apple-silicon)     → build/AppleSilicon/Tubed.app, build/Tubed-<version>-AppleSilicon.zip
#   x86_64     Intel only (alias: intel)                     → build/Intel/Tubed.app, build/Tubed-<version>-Intel.zip
#   all        arm64 + x86_64: the two zips attached to a GitHub release
set -euo pipefail

SCRIPT="${0:A}"   # absolute path; inside functions zsh's $0 is the function name
cd "${SCRIPT:h}/.."
ROOT=$PWD
BUILD="$ROOT/build"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
# SwiftPM records the deployment target as the SDK version. Stamp the real SDK so
# macOS 26+ gives the app the current system look (Liquid Glass) instead of a
# compatibility mode. The minimum stays macOS 15.0.
SDK_VERSION="$(xcrun --show-sdk-version)"

usage() {
  sed -n '2,8p' "$SCRIPT" | sed 's/^# \{0,1\}//'
  exit "${1:-1}"
}

ensure_icon() {
  [[ -f Resources/AppIcon.icns ]] && return
  echo "→ Rendering app icon…"
  local iconset="$BUILD/AppIcon.iconset"
  rm -rf "$iconset"
  swift scripts/make-icon.swift "$iconset"
  iconutil -c icns "$iconset" -o Resources/AppIcon.icns
  rm -rf "$iconset"
}

# build_one <label> <app path> <zip path> <arch>...
build_one() {
  local label=$1 app=$2 zip=$3
  shift 3
  local arch_flags=()
  for a in "$@"; do arch_flags+=(--arch "$a"); done

  echo "→ [$label] Compiling ($*, release)…"
  swift build -c release "${arch_flags[@]}"
  local bin="$(swift build -c release "${arch_flags[@]}" --show-bin-path)/Tubed"

  echo "→ [$label] Assembling $app…"
  rm -rf "$app"
  mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
  vtool -set-build-version macos 15.0 "$SDK_VERSION" -replace -output "$app/Contents/MacOS/Tubed" "$bin" 2>/dev/null
  cp Resources/Info.plist "$app/Contents/Info.plist"
  cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"

  echo "→ [$label] Signing (ad-hoc)…"
  codesign --force --deep --sign - "$app"

  echo "→ [$label] Zipping…"
  rm -f "$zip"
  ditto -c -k --keepParent "$app" "$zip"

  echo "✓ [$label] $app"
  echo "  architectures: $(lipo -archs "$app/Contents/MacOS/Tubed")"
  echo "  app size:      $(du -sh "$app" | awk '{print $1}')"
  echo "  zip:           $zip"
  echo "  sha256:        $(shasum -a 256 "$zip" | awk '{print $1}')"
}

build_arm64() {
  build_one "Apple Silicon" "$BUILD/AppleSilicon/Tubed.app" "$BUILD/Tubed-$VERSION-AppleSilicon.zip" arm64
}

build_x86_64() {
  build_one "Intel" "$BUILD/Intel/Tubed.app" "$BUILD/Tubed-$VERSION-Intel.zip" x86_64
}

TARGET="${1:-universal}"
mkdir -p "$BUILD"
ensure_icon

case "$TARGET" in
  universal)            build_one "Universal" "$BUILD/Tubed.app" "$BUILD/Tubed.zip" arm64 x86_64 ;;
  arm64|apple-silicon)  build_arm64 ;;
  x86_64|intel)         build_x86_64 ;;
  all)                  build_arm64; echo; build_x86_64 ;;
  -h|--help|help)       usage 0 ;;
  *)                    echo "Unknown target: $TARGET"; echo; usage ;;
esac
