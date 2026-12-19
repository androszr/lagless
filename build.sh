#!/bin/bash
# Build Lagless.app (universal: Apple Silicon + Intel).
# Usage: ./build.sh [--dmg] [--install]
#   --dmg      also make build/Lagless-<version>.dmg (drag-to-Applications disk image)
#   --install  also copy the app to /Applications and quit any running copy
set -euo pipefail
cd "$(dirname "$0")"

VERSION="1.0.0"
B=./build
APP="$B/Lagless.app"
DMG=0; INSTALL=0
for arg in "$@"; do
  case "$arg" in
    --dmg) DMG=1 ;;
    --install) INSTALL=1 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

rm -rf "$B"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

for arch in arm64 x86_64; do
  swiftc -O -target "$arch-apple-macos13.0" -o "$B/Lagless-$arch" main.swift
done
lipo -create -output "$APP/Contents/MacOS/Lagless" "$B/Lagless-arm64" "$B/Lagless-x86_64"
rm "$B/Lagless-arm64" "$B/Lagless-x86_64"

swiftc -o "$B/make_icon" make_icon.swift
"$B/make_icon" "$B/AppIcon.iconset"
iconutil -c icns "$B/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Lagless</string>
  <key>CFBundleDisplayName</key><string>Lagless</string>
  <key>CFBundleIdentifier</key><string>io.github.androszr.lagless</string>
  <key>CFBundleExecutable</key><string>Lagless</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
</dict></plist>
PLIST

codesign --force --deep -s - "$APP"
echo "Built $APP ($VERSION)"

if [ "$DMG" = 1 ]; then
  STAGE="$B/dmg"
  mkdir -p "$STAGE"
  cp -R "$APP" "$STAGE/"
  ln -s /Applications "$STAGE/Applications"
  hdiutil create -quiet -volname "Lagless" -srcfolder "$STAGE" -ov -format UDZO "$B/Lagless-$VERSION.dmg"
  rm -rf "$STAGE"
  echo "Built $B/Lagless-$VERSION.dmg"
fi

if [ "$INSTALL" = 1 ]; then
  pkill -x Lagless 2>/dev/null || true
  rm -rf "/Applications/Lagless.app"
  cp -R "$APP" /Applications/
  echo "Installed /Applications/Lagless.app"
fi
