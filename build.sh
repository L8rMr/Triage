#!/bin/bash
# Builds Triage.app into ./build and opens it. Needs Xcode or the Command Line Tools (Swift 5.9+).
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP="build/Triage.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Triage "$APP/Contents/MacOS/Triage"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp -R Resources/Fonts "$APP/Contents/Resources/Fonts"   # theme fonts
cp -R Themes "$APP/Contents/Resources/Themes"           # icons, fonts, and colors every app of ours shares

# App icon from the 1024px master
ICONSET="build/AppIcon.iconset"
rm -rf "$ICONSET"; mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  m=Resources/AppIcon-1024.png; [ $s = 16 ] && m=Resources/AppIcon-small-1024.png   # a simpler drawing at 16px
  sips -z $s $s $m --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  d=$((s*2)); sips -z $d $d Resources/AppIcon-1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

codesign --force --deep --sign - "$APP"
echo "✓ Built $APP"
open "$APP"
