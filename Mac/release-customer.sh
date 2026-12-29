# The customer half of release.sh (`./release.sh --release`), sourced by it: NAME, BUNDLE_ID, TEAM, VERSION, BUILD
# and XG are already set and the icon is made. Builds, signs with Developer ID (hardened runtime, secure timestamp),
# notarizes and staples the app and the DMG. Never installs anything and never touches the Dock.

die() { echo "✗ $*"; exit 1; }
PB=/usr/libexec/PlistBuddy
plist_set() { # key type value
  $PB -c "Delete :$1" Resources/Info.plist >/dev/null 2>&1 || true
  $PB -c "Add :$1 $2 $3" Resources/Info.plist || die "Couldn't write $1 into Info.plist"
}

VERSION="${TRIAGE_VERSION:-$VERSION}"
COMMIT=$(git rev-parse HEAD 2>/dev/null || true)
echo "▸ Customer build: $NAME $VERSION ($BUILD)"

# Stamp Info.plist for this build and put the original back afterwards.
mkdir -p build dist
cp Resources/Info.plist build/Info.plist.orig
trap 'cp build/Info.plist.orig Resources/Info.plist' EXIT
plist_set CFBundleShortVersionString string "$VERSION"
plist_set CFBundleVersion string "$BUILD"        # Sparkle compares this number
plist_set TriageRelease bool true                # turns on Sparkle and hides developer-only settings
[ -n "$COMMIT" ] && plist_set TriageCommit string "$COMMIT"
plist_set TriageBuildDate string "$(date -u +%Y-%m-%d)"   # a license key unlocks builds released before its updates-until
# opt-in crash reports: without an address the feature isn't in this build at all (Tools/CRASH_REPORTS.md)
[ -n "${TRIAGE_CRASH_DSN:-}" ] && plist_set TriageCrashDSN string "$TRIAGE_CRASH_DSN"
if [ -z "$($PB -c 'Print :SUPublicEDKey' Resources/Info.plist 2>/dev/null)" ] && [ -n "${SPARKLE_PUBLIC_KEY:-}" ]; then
  plist_set SUPublicEDKey string "$SPARKLE_PUBLIC_KEY"
fi
if [ -z "$($PB -c 'Print :SUPublicEDKey' Resources/Info.plist 2>/dev/null)" ]; then
  # a tagged release without it would ship copies that can never update themselves
  [ -n "${REQUIRE_SPARKLE:-}" ] && die "No SUPublicEDKey (Info.plist or the SPARKLE_PUBLIC_KEY variable): refusing to ship a release that can't update."
  echo "▸ Note: no SUPublicEDKey (Info.plist or SPARKLE_PUBLIC_KEY), so this copy can't update itself."
fi

echo "▸ Archiving with Xcode…"
(cd Mac && "$XG" generate --quiet) || die "XcodeGen failed"
ARCHIVE="build/$NAME.xcarchive"
rm -rf "$ARCHIVE"
# Unsigned here: the Developer ID signature is applied below, to every part. (Signing "to run locally" first worked in
# Xcode 27.3, but 27.2 asks for a provisioning profile because of iCloud.)
xcodebuild archive -project Mac/TriageMac.xcodeproj -scheme Triage -configuration Release \
  -derivedDataPath build/dd -archivePath "$ARCHIVE" \
  DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY= PROVISIONING_PROFILE_SPECIFIER= CODE_SIGNING_ALLOWED=NO \
  ENABLE_HARDENED_RUNTIME=YES CURRENT_PROJECT_VERSION="$BUILD" MARKETING_VERSION="$VERSION" -quiet \
  || die "The Xcode archive failed"

EXPORT="build/export"
APP="$EXPORT/$NAME.app"
rm -rf "$EXPORT"; mkdir -p "$EXPORT"
SIGNED="no"
LOCAL_ID="${DEVELOPER_ID_IDENTITY:-}"
[ -n "$LOCAL_ID" ] || LOCAL_ID=$(security find-identity -v -p codesigning 2>/dev/null | grep "Developer ID Application" | head -1 | sed -E 's/.*"(.*)"/\1/' || true)

sign() { codesign --force --sign "$DEVELOPER_ID_IDENTITY" --options runtime --timestamp "$@" || die "codesign failed on ${*: -1}"; }

if [ -n "${DEVELOPER_ID_IDENTITY:-}" ]; then
  echo "▸ Signing with ${DEVELOPER_ID_IDENTITY}…"
  [ -f "${MAC_PROVISION_PROFILE:-}" ] || die "DEVELOPER_ID_IDENTITY needs MAC_PROVISION_PROFILE: a Developer ID provisioning profile for $BUNDLE_ID with iCloud"
  ditto "$ARCHIVE/Products/Applications/$NAME.app" "$APP"
  cp "$MAC_PROVISION_PROFILE" "$APP/Contents/embedded.provisionprofile"
  ENT="build/release.entitlements"
  cp Mac/Triage.entitlements "$ENT"
  $PB -c "Add :com.apple.application-identifier string $TEAM.$BUNDLE_ID" "$ENT"
  $PB -c "Add :com.apple.developer.team-identifier string $TEAM" "$ENT"
  # inside out, the way Sparkle's docs lay it out
  SP="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
  if [ -d "$SP" ]; then
    [ -e "$SP/XPCServices/Installer.xpc" ] && sign "$SP/XPCServices/Installer.xpc"
    [ -e "$SP/XPCServices/Downloader.xpc" ] && sign --preserve-metadata=entitlements "$SP/XPCServices/Downloader.xpc"
    [ -e "$SP/Autoupdate" ] && sign "$SP/Autoupdate"
    [ -e "$SP/Updater.app" ] && sign "$SP/Updater.app"
    sign "$APP/Contents/Frameworks/Sparkle.framework"
  fi
  # every other library inside (Sentry, and whatever comes next): one left with its own signature and Apple refuses the lot
  for f in "$APP/Contents/Frameworks/"*; do
    [ -e "$f" ] && [ "$(basename "$f")" != "Sparkle.framework" ] && sign "$f"
  done
  sign --entitlements "$ENT" "$APP"
  SIGNED="yes"
elif { [ -n "${ASC_KEY_ID:-}" ] && [ -n "${ASC_ISSUER_ID:-}" ] && [ -f "${ASC_KEY_PATH:-}" ]; } || [ -n "$LOCAL_ID" ]; then
  echo "▸ Exporting with Developer ID…"
  AUTH=()
  [ -f "${ASC_KEY_PATH:-}" ] && AUTH=(-authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
  cat > build/ExportOptions.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key><string>developer-id</string>
    <key>teamID</key><string>$TEAM</string>
    <key>signingStyle</key><string>automatic</string>
</dict>
</plist>
PLIST
  xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist build/ExportOptions.plist \
    -exportPath "$EXPORT" -allowProvisioningUpdates ${AUTH[@]+"${AUTH[@]}"} || die "Developer ID export failed"
  SIGNED="yes"
else
  echo "▸ No Developer ID (DEVELOPER_ID_IDENTITY, an ASC API key, or a Developer ID certificate in the keychain):"
  echo "  this DMG is NOT for customers. macOS will block it on other Macs."
  ditto "$ARCHIVE/Products/Applications/$NAME.app" "$APP"
fi

if [ "$SIGNED" = "yes" ]; then
  codesign --verify --deep --strict --verbose=2 "$APP" || die "The signature doesn't verify"
  INFO=$(codesign -dvv "$APP" 2>&1)
  echo "$INFO" | grep -q "Authority=Developer ID Application" || die "Not signed with a Developer ID Application certificate"
  echo "$INFO" | grep -Eq "flags=.*runtime" || die "The hardened runtime is off (notarization would refuse it)"
  echo "$INFO" | grep -q "^Timestamp=" || die "The signature has no secure timestamp"
  for f in "$APP/Contents/Frameworks/"*; do
    [ -e "$f" ] || continue
    I=$(codesign -dvv "$f" 2>&1)
    echo "$I" | grep -q "Authority=Developer ID Application" && echo "$I" | grep -q "^Timestamp=" || die "$(basename "$f") isn't signed for release (Apple would refuse the whole app)"
  done
fi

# Notarization: an API key (NOTARY_*, falling back to the ASC key) or a keychain profile.
NOTARY_KEY_ID="${NOTARY_KEY_ID:-${ASC_KEY_ID:-}}"
NOTARY_ISSUER="${NOTARY_ISSUER:-${ASC_ISSUER_ID:-}}"
NOTARY_KEY_PATH="${NOTARY_KEY_PATH:-${ASC_KEY_PATH:-}}"
NOTARY=()
if [ -n "$NOTARY_KEY_ID" ] && [ -n "$NOTARY_ISSUER" ] && [ -f "$NOTARY_KEY_PATH" ]; then
  NOTARY=(--key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER")
elif [ -n "${TRIAGE_NOTARY_PROFILE:-}" ]; then
  NOTARY=(--keychain-profile "$TRIAGE_NOTARY_PROFILE")
fi
NOTARIZED="no"
notarize() { # file-to-submit
  echo "▸ Notarizing $(basename "$1") (this takes a few minutes)…"
  local out id
  out=$(xcrun notarytool submit "$1" "${NOTARY[@]}" --wait --output-format json 2>&1)
  echo "$out"
  if ! echo "$out" | grep -Eq '"status" *: *"Accepted"'; then
    id=$(echo "$out" | sed -nE 's/.*"id" *: *"([^"]+)".*/\1/p' | head -1)
    [ -n "$id" ] && xcrun notarytool log "$id" "${NOTARY[@]}" || true
    die "Apple didn't accept $(basename "$1")"
  fi
}

if [ "$SIGNED" = "yes" ] && [ ${#NOTARY[@]} -gt 0 ]; then
  ditto -c -k --keepParent "$APP" "build/$NAME-notarize.zip"
  notarize "build/$NAME-notarize.zip"
  xcrun stapler staple "$APP" || die "Couldn't staple the app"
  rm -f "build/$NAME-notarize.zip"
  NOTARIZED="yes"
elif [ "$SIGNED" = "yes" ]; then
  echo "▸ Skipping notarization: set NOTARY_KEY_ID, NOTARY_ISSUER and NOTARY_KEY_PATH (or TRIAGE_NOTARY_PROFILE)."
fi

echo "▸ Making the DMG…"
STAGE="build/dmg"
rm -rf "$STAGE"; mkdir -p "$STAGE"
ditto "$APP" "$STAGE/$NAME.app"
ln -s /Applications "$STAGE/Applications"
DMG="dist/$NAME-$VERSION.dmg"
rm -f "$DMG"
# macOS sometimes says the disk image is busy (Spotlight or its malware check is looking at it); a moment later it works
for try in 1 2 3 4 5; do
  hdiutil create -volname "$NAME" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null && break
  [ "$try" = 5 ] && die "hdiutil failed"
  sleep $((try * 5))
done
rm -rf "$STAGE"
if [ "$SIGNED" = "yes" ] && [ -n "$LOCAL_ID" ]; then
  codesign --force --sign "$LOCAL_ID" --timestamp "$DMG" || die "Couldn't sign the DMG"
fi
if [ "$NOTARIZED" = "yes" ]; then
  notarize "$DMG"
  xcrun stapler staple "$DMG" || die "Couldn't staple the DMG"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG" || echo "▸ (Gatekeeper check warning)"
fi

# What CI needs for the appcast and the release
{
  echo "VERSION=$VERSION"
  echo "BUILD=$BUILD"
  echo "DMG=$DMG"
  echo "SIGNED=$SIGNED"
  echo "NOTARIZED=$NOTARIZED"
} > build/release.env

echo ""
echo "✓ $DMG  (Developer ID: $SIGNED · notarized: $NOTARIZED)"
shasum -a 256 "$DMG"
exit 0
