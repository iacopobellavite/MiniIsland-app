#!/bin/bash
# Builds build/MiniIsland.app (needs macOS with Swift; GitHub Actions runs this for you).
set -euo pipefail
cd "$(dirname "$0")"
APP=build/MiniIsland.app
rm -rf build && mkdir -p "$APP/Contents/MacOS"
swiftc -O -swift-version 5 -target arm64-apple-macos14.0 Sources/*.swift -o "$APP/Contents/MacOS/MiniIsland"
cp Info.plist "$APP/Contents/"
# App icon: icon.png -> AppIcon.icns
ICONSET=build/AppIcon.iconset && mkdir -p "$ICONSET" "$APP/Contents/Resources"
for s in 16 32 128 256 512; do
  sips -z $s $s icon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) icon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
# Ad-hoc, but with a name-based designated requirement so macOS (TCC) keeps the Accessibility /
# Spotify permissions across updates instead of tying them to this exact build.
codesign --force -s - -r '=designated => identifier "com.iacopobellavite.MiniIsland"' "$APP"
codesign -d -r- "$APP"
