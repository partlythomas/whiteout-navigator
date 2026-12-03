#!/usr/bin/env bash
# Makes the App Store screenshots in English and Norwegian (#13).
#
#   scripts/app-store-screenshots.sh                 # default device
#   DEVICE="iPhone 17 Pro Max" scripts/app-store-screenshots.sh
#   scripts/app-store-screenshots.sh <extra xcodebuild settings>
#
# The device must be a 6.9-inch iPhone (1320 x 2868 px), the size App Store Connect asks for.
# Needs the internet: the map uses live OpenTopoMap tiles.
set -euo pipefail

cd "$(dirname "$0")/.."
DEVICE="${DEVICE:-iPhone 18 Pro Max}"
OUT="$PWD/docs/app-store/screenshots"

UDID=$(xcrun simctl list devices available -j |
  python3 -c 'import json,sys; n=sys.argv[1]; print(next((d["udid"] for r in json.load(sys.stdin)["devices"].values() for d in r if d["name"]==n), ""))' "$DEVICE")
if [ -z "$UDID" ]; then
  echo "No simulator named '$DEVICE'. Pick one with: xcrun simctl list devices available" >&2
  exit 1
fi

xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null
# A clean status bar: 9:41, full battery, full signal.
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 \
  --cellularMode active --cellularBars 4 --wifiBars 3
trap 'xcrun simctl status_bar "$UDID" clear; xcrun simctl location "$UDID" clear' EXIT
# A slowly moving position south-west of the seeded target, heading north-east: the map then
# shows the arrow, the heading line and the line to the target.
xcrun simctl privacy "$UDID" grant location-always com.partlythomas.whiteoutnavigator 2>/dev/null || true
xcrun simctl location "$UDID" start --speed=1.5 61.5000,8.4950 61.5080,8.5080 61.5160,8.5210

rm -rf "$OUT/en" "$OUT/nb"
TEST_RUNNER_STORE_SCREENSHOT_DIR="$OUT" xcodebuild test \
  -project WhiteoutNavigator.xcodeproj -scheme WhiteoutNavigator \
  -destination "platform=iOS Simulator,id=$UDID" \
  -only-testing:WhiteoutNavigatorUITests/AppStoreScreenshots "$@"

echo "Screenshots:"
ls -1 "$OUT"/en "$OUT"/nb
