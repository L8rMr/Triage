for f in /tmp/ui-*.png; do sips -Z 1300 -s format jpeg -s formatOptions 75 $f --out out/$(cat .github/try/TAG)/$(basename ${f%.png}).jpg >/dev/null; done
W=12
for t in $(cat .github/try/THEMES); do o="-theme.choice $t -theme.mode light"; d $t-root filesroot $o; d $t-folder filespc $o; done
