# The word more in THEMES: Triage in the dark, and its other pages and sheets. The word pad: the iPad.
if grep -qw "more\|pad" .github/try/THEMES; then
  l="-theme.choice vitalos -theme.mode light"; k="-theme.choice vitalos -theme.mode dark"
  if grep -qw more .github/try/THEMES; then
  for p in home heart tools settings filesroot; do W=6 d x-dark-$p $p $k; done; W=6 d x-dark-needs home -asks YES $k; W=7 d x-dark-ask ask -asks YES $k; W=7 d x-dark-remote remoteup $k; d x-dark-space space $k; W=6 d x-dark-appearance appearance $k
  W=7 d x-remote remoteup $l; W=8 d x-home-end home -shot.end YES $l; d x-settings-end settings -shot.end YES $l; d x-files filesroot $l
  for p in space quit computers t-diskmap t-uninstall t-history t-sound t-wifi t-rename t-clips t-drives howto locked log beat; do W=6 d x-$p $p $l; done
  fi
  if grep -qw pad .github/try/THEMES; then xcrun simctl shutdown "$id"
  pd=$(xcrun simctl list devicetypes | grep -E "iPad Pro.*11" | tail -n1 | sed -E 's/.*\((com\.apple[^)]*)\).*/\1/'); id=$(xcrun simctl create pad "$pd" "$rt"); xcrun simctl boot "$id"; xcrun simctl bootstatus "$id" -b >/dev/null; xcrun simctl install "$id" "$app"
  xcrun simctl status_bar "$id" override --time "9:41" --batteryState charged --batteryLevel 100
  W=10 d y-pad-home home $l; for p in heart tools files space apps settings; do W=6 d y-pad-$p $p $l; done; W=6 d y-pad-dark home $k; fi
fi
