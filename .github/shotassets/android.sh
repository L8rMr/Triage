mkdir -p out/android; A=com.alenlvovich.triage; adb install -r -g /tmp/t.apk; adb shell settings put system font_scale 1.0
adb shell settings put global sysui_demo_allowed 1; adb shell am broadcast -a com.android.systemui.demo -e command clock -e hhmm 0941 >/dev/null
s() { n=$1; shift; adb shell am force-stop $A; adb shell am start -W -n $A/.MainActivity "$@" >/dev/null; sleep 5; adb exec-out screencap -p > /tmp/s.png; python3 - "$n" <<'P'
import sys,subprocess
subprocess.run(["convert","/tmp/s.png","-resize","x1300","-quality","72",f"out/android/{sys.argv[1]}.jpg"])
P
}
which convert || sudo apt-get install -y -q imagemagick >/dev/null
s 01-first-open; s 01-first-open
s 02-home --es demo home; adb shell input swipe 500 1900 500 500 200; sleep 2; adb exec-out screencap -p > /tmp/s.png; convert /tmp/s.png -resize x1300 -quality 72 out/android/03-home-scrolled.jpg
s 06-apps --es demo apps; s 04-heart --es demo heart; s 09-files --es demo files; s 13-tools --es demo tools; adb shell input swipe 500 1900 500 300 200; sleep 2; adb exec-out screencap -p > /tmp/s.png; convert /tmp/s.png -resize x1300 -quality 72 out/android/14-tools-scrolled.jpg
s 15-space --es demo space; for t in diskmap dupes startup alerts sensors history browsers; do s 16-tool-$t --es demo tool/$t; done
s 40-settings --es demo settings; for p in general computer appearance remote computers help pro; do s 41-settings-$p --es demo settings --es page $p; done
s 43-howto --es demo help; s 44-alerts --es demo alerts; s 45-remote --es demo remote; ls out/android | wc -l
