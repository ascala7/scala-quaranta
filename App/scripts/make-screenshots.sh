#!/bin/zsh
# App Store screenshots: runs the AppStoreScreenshots UI test on a 6.9" iPhone simulator
# (1320 × 2868, the size App Store Connect requires) with a clean status bar.
#
#   scripts/make-screenshots.sh [output-folder]     # default: ../assets/appstore/screenshots
#   DEVICE="iPad Pro 13-inch (M5)" scripts/make-screenshots.sh   # iPad: …/screenshots/ipad
#   DEVICE="iPhone Duo" scripts/make-screenshots.sh              # Duo: …/screenshots/duo
#
# Scenes are seeded, so re-running gives the same pictures. Each run overwrites the eight files
# (1-splash.png … 8-rules.png) and touches nothing else in the folder. Set DEVICE to use another
# simulator; App Store Connect needs the 13" iPad set (2064 × 2752) as well as the iPhone one.
set -euo pipefail
here=${0:A:h}
app=$here/..
device=${DEVICE:-"iPhone 17 Pro Max"}
default=$app/../assets/appstore/screenshots
[[ $device == iPad* ]] && default=$default/ipad
[[ $device == *Duo* ]] && default=$default/duo
out=${1:-$default}
mkdir -p $out
out=${out:A}

udid=$(xcrun simctl list devices available -j | python3 -c "
import json, sys
name = sys.argv[1]
for runtime, devs in json.load(sys.stdin)['devices'].items():
    if 'iOS' in runtime:
        for d in devs:
            if d['name'] == name: print(d['udid']); sys.exit()
" "$device")
[[ -n $udid ]] || { echo "No simulator named $device" >&2; exit 1; }

xcrun simctl boot $udid 2>/dev/null || true
xcrun simctl bootstatus $udid -b >/dev/null
xcrun simctl ui $udid content_size large
xcrun simctl status_bar $udid override --time 9:41 --dataNetwork wifi --wifiMode active \
  --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100

(cd $app && xcodegen generate -q)
TEST_RUNNER_SCREENSHOT_DIR=$out xcodebuild -project $app/ScalaQuaranta.xcodeproj \
  -scheme ScalaQuaranta -destination "id=$udid" \
  -only-testing:ScalaQuarantaUITests/AppStoreScreenshots test -quiet

xcrun simctl status_bar $udid clear
ls $out
echo "screenshots → $out"
