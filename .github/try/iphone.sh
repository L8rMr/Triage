set +e
mkdir -p out/$(cat .github/try/TAG); L=$PWD/out/$(cat .github/try/TAG)/log.txt
brew install xcodegen >/dev/null 2>&1; (cd iOS && xcodegen generate >/dev/null)
kind=build; [[ " $* " == *" test "* ]] && kind=build-for-testing
(cd iOS && xcodebuild $kind -project TriageRemote.xcodeproj -scheme Triage -configuration Debug -sdk iphonesimulator -derivedDataPath /tmp/dd -destination 'generic/platform=iOS Simulator' CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= PROVISIONING_PROFILE_SPECIFIER= 2>&1) | grep -E "error:|BUILD" | sort -u | tail -n 80 > $L
app=$(ls -d /tmp/dd/Build/Products/Debug-iphonesimulator/Triage.app 2>/dev/null); [ -d "$app" ] || exit 0
grep -q "error:" $L && exit 0
bid=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$app/Info.plist")
dt=$(xcrun simctl list devicetypes | grep -E "iPhone 1[67] Pro \(" | tail -n1 | sed -E 's/.*\((com\.apple[^)]*)\).*/\1/')
rt=$(xcrun simctl list runtimes | grep -E '^iOS' | grep -vE 'iPhone[0-9]|iPad[0-9]' | tail -n1 | sed -E 's/.* - (com\.apple[^ ]*).*/\1/')
duo=$(xcrun simctl list devicetypes | grep "iPhone Duo" | tail -n1 | sed -E "s/.*\((com[^)]*)\).*/\1/"); [ -n "$duo" ] && dt=$duo; python3 .github/try/demo.py /tmp/demo.json; echo "SAW device $dt $rt" >> $L
read -r dt rt <<<"$(xcrun simctl list -j | python3 -c 'import json,sys; j=json.load(sys.stdin); r=[x for x in j["runtimes"] if x["isAvailable"] and x["platform"]=="iOS"]; a=[(d["identifier"],x["identifier"]) for x in r for d in x["supportedDeviceTypes"] if d["name"] in ("iPhone 17 Pro","iPhone 18 Pro")] or [(d["identifier"],x["identifier"]) for x in r for d in x["supportedDeviceTypes"] if d["productFamily"]=="iPhone"]; print(*a[-1])')"; echo "SAW device $dt $rt" >> $L
id=$(xcrun simctl create ux "$dt" "$rt" 2>>$L | tail -n1); echo "SAW id $id" >> $L; xcrun simctl boot "$id" 2>>$L; xcrun simctl bootstatus "$id" -b | tail -1 >> $L
xcrun simctl install "$id" "$app"; xcrun simctl privacy "$id" grant photos $bid
if [[ $kind == build-for-testing ]]; then
  (cd iOS && xcodebuild test-without-building -project TriageRemote.xcodeproj -scheme Triage -derivedDataPath /tmp/dd -destination "id=$id" 2>&1) | grep -E "error:|failed|Executed|TEST|Restarting|crash|SAW" | tail -n 60 >> $L
fi
[[ " $* " == *" shots "* ]] || exit 0
python3 .github/try/demo.py /tmp/demo.json; cp .github/try/desk2.jpg /tmp/frame.jpg
xcrun simctl status_bar "$id" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
snap() { n="$1"; shift; xcrun simctl launch --terminate-running-process "$id" "$bid" "$@" >/dev/null 2>&1; sleep ${W:-5}; xcrun simctl io "$id" screenshot /tmp/s.png >/dev/null 2>&1; sips -Z 1300 -s format jpeg -s formatOptions 72 /tmp/s.png --out "out/$(cat .github/try/TAG)/$n.jpg" >/dev/null; }
d() { n="$1"; s="$2"; shift 2; snap "$n" -demo -shot "$s" -demoFile /tmp/demo.json -remoteFrame /tmp/frame.jpg "$@"; }
source .github/try/shots.sh
