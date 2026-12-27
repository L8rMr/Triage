#!/bin/bash
# Builds Triage for the Mac. Two ways:
#   ./release.sh            Developer build (Build Triage.command, and the updater on developer copies): a Release
#                           Triage.app signed with your Xcode identity, installed in /Applications, plus a DMG in ./dist.
#                           Builds through Xcode (signed for iCloud); falls back to SwiftPM if that fails.
#   ./release.sh --release  Customer build: Developer ID signed with the hardened runtime, notarized and stapled,
#                           app and DMG in ./dist. Never installs anything. Each missing credential is skipped with a note.
# Customer builds read these (all optional):
#   TRIAGE_VERSION                                    version to stamp (default: Info.plist's)
#   DEVELOPER_ID_IDENTITY + MAC_PROVISION_PROFILE     sign by hand with this keychain identity ("Developer ID Application: …")
#                                                     and a Developer ID provisioning profile (iCloud needs one)
#   ASC_KEY_ID + ASC_ISSUER_ID + ASC_KEY_PATH         App Store Connect API key: Xcode exports with the cloud-managed
#                                                     Developer ID certificate (what CI uses)
#   NOTARY_KEY_ID + NOTARY_ISSUER + NOTARY_KEY_PATH   notarytool API key (defaults to the ASC key), or
#   TRIAGE_NOTARY_PROFILE                             a keychain profile from `xcrun notarytool store-credentials`
#   SPARKLE_PUBLIC_KEY                                EdDSA public key for updates, when Info.plist's SUPublicEDKey is empty
set -uo pipefail
cd "$(dirname "$0")"

NAME="Triage"
BUNDLE_ID="com.alenlvovich.triage"
TEAM="5ZC643A2XK"
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist 2>/dev/null || echo "1.0")
BUILD=$(date +%Y%m%d%H%M)
MODE="dev"; [ "${1:-}" = "--release" ] || [ -n "${TRIAGE_RELEASE:-}" ] && MODE="release"

echo "▸ Icon…"
ICONSET="build/AppIcon.iconset"
mkdir -p build Mac/Generated
rm -rf "$ICONSET"; mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  m=Resources/AppIcon-1024.png; [ $s = 16 ] && m=Resources/AppIcon-small-1024.png   # a simpler drawing at 16px
  sips -z $s $s $m --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  d=$((s*2)); sips -z $d $d Resources/AppIcon-1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o Mac/Generated/AppIcon.icns

# XcodeGen, pinned to one version and checked against its known SHA-256
XG_VERSION="2.49.0"
XG_SHA256="ae5598b33a19ad1e23e775d6648f97375c3529c970905f489358a21055b65e53"
TOOLS="$HOME/.triage-tools"
XG="$(command -v xcodegen || true)"
if [ -z "$XG" ]; then
  XG="$TOOLS/xcodegen-$XG_VERSION/xcodegen/bin/xcodegen"
  if [ ! -x "$XG" ]; then
    echo "▸ Getting XcodeGen $XG_VERSION (one time)…"
    mkdir -p "$TOOLS/xcodegen-$XG_VERSION"
    ZIP="$TOOLS/xcodegen-$XG_VERSION/xcodegen.zip"
    curl -fsSL -o "$ZIP" "https://github.com/yonaskolb/XcodeGen/releases/download/$XG_VERSION/xcodegen.zip" || { echo "✗ Couldn't download XcodeGen"; exit 1; }
    if [ "$(shasum -a 256 "$ZIP" | cut -d' ' -f1)" != "$XG_SHA256" ]; then rm -f "$ZIP"; echo "✗ XcodeGen download didn't match its checksum"; exit 1; fi
    (cd "$TOOLS/xcodegen-$XG_VERSION" && unzip -oq xcodegen.zip && rm xcodegen.zip)
  fi
fi

if [ "$MODE" = "release" ]; then
  # shellcheck source=/dev/null
  . "$(pwd)/Mac/release-customer.sh"
  exit $?
fi

APP=""
echo "▸ Building $NAME $VERSION ($BUILD) with Xcode…"
if (cd Mac && "$XG" generate --quiet) && xcodebuild -project Mac/TriageMac.xcodeproj -scheme Triage -configuration Release \
     -derivedDataPath build/dd -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
     CURRENT_PROJECT_VERSION="$BUILD" -quiet build; then
  APP="build/dd/Build/Products/Release/$NAME.app"
  echo "▸ Signed by Xcode (iCloud on)"
else
  echo "▸ Xcode build failed: falling back to SwiftPM (works, but without iCloud)"
  swift build -c release || exit 1
  APP="build/$NAME.app"
  rm -rf "$APP"
  mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
  cp ".build/release/$NAME" "$APP/Contents/MacOS/$NAME"
  cp Resources/Info.plist "$APP/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD" "$APP/Contents/Info.plist" 2>/dev/null \
    || /usr/libexec/PlistBuddy -c "Add :CFBundleVersion string $BUILD" "$APP/Contents/Info.plist"
  cp -R Resources/Fonts "$APP/Contents/Resources/Fonts"
  cp -R Themes "$APP/Contents/Resources/Themes"
  cp Mac/Generated/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
  IDENTITY=$(security find-identity -v -p codesigning | grep -E "Apple Development|Developer ID Application" | head -1 | sed -E 's/.*"(.*)"/\1/' || true)
  if [ -n "$IDENTITY" ]; then
    codesign --force --deep --timestamp=none --sign "$IDENTITY" --identifier "$BUNDLE_ID" "$APP"
  else
    codesign --force --deep --sign - --identifier "$BUNDLE_ID" "$APP"
  fi
fi
codesign --verify --deep --strict "$APP" || echo "▸ (signature check warning)"

echo "▸ Installing in /Applications…"
osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
osascript -e 'tell application id "com.alenlvovich.vitalos" to quit' >/dev/null 2>&1 || true
rm -rf "/Applications/VitalOS.app" "$HOME/Applications/VitalOS.app"
sleep 1
rm -rf "/Applications/$NAME.app"
ditto "$APP" "/Applications/$NAME.app"
rm -rf "$HOME/Applications/$NAME.app"
touch "/Applications/$NAME.app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/$NAME.app" >/dev/null 2>&1 || true
[ -n "${TRIAGE_UPDATE:-}" ] || killall Dock >/dev/null 2>&1 || true

if [ -n "${TRIAGE_UPDATE:-}" ]; then
  echo "✓ Updated: /Applications/$NAME.app"
  open "/Applications/$NAME.app"
  exit 0
fi

echo "▸ Making the DMG…"
mkdir -p dist
STAGE="build/dmg"
rm -rf "$STAGE"; mkdir -p "$STAGE"
ditto "$APP" "$STAGE/$NAME.app"
ln -s /Applications "$STAGE/Applications"
DMG="dist/$NAME-$VERSION.dmg"
rm -f "$DMG"
# macOS sometimes says the disk image is busy (Spotlight or its malware check is looking at it); a moment later it works
for try in 1 2 3 4 5; do
  hdiutil create -volname "$NAME" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null && break
  [ "$try" = 5 ] && exit 1
  sleep $((try * 5))
done
rm -rf "$STAGE" "$ICONSET"

echo ""
echo "✓ Installed: /Applications/$NAME.app"
echo "✓ Installer: $(pwd)/$DMG"
open "/Applications/$NAME.app"
