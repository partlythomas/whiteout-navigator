#!/usr/bin/env bash
# Makes the README screenshots in docs/screenshots (#30).
#
#   scripts/readme-screenshots.sh                 # default device
#   DEVICE="iPhone 17" scripts/readme-screenshots.sh
#   scripts/readme-screenshots.sh <extra xcodebuild settings>
#
# Needs the internet: the map uses live OpenTopoMap tiles.
set -euo pipefail

cd "$(dirname "$0")/.."
DEVICE="${DEVICE:-iPhone 18 Pro Max}"
OUT="$PWD/docs/screenshots"

UDID=$(xcrun simctl list devices available -j |
  python3 -c 'import json,sys; n=sys.argv[1]; print(next((d["udid"] for r in json.load(sys.stdin)["devices"].values() for d in r if d["name"]==n), ""))' "$DEVICE")
if [ -z "$UDID" ]; then
  echo "No simulator named '$DEVICE'. Pick one with: xcrun simctl list devices available" >&2
  exit 1
fi

xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 \
  --cellularMode active --cellularBars 4 --wifiBars 3
trap 'xcrun simctl status_bar "$UDID" clear; xcrun simctl location "$UDID" clear' EXIT
# A slowly moving position south-west of the seeded target, heading north-east: the map then
# shows the arrow, the heading line and the line to the target.
xcrun simctl privacy "$UDID" grant location-always com.partlythomas.whiteoutnavigator 2>/dev/null || true
xcrun simctl location "$UDID" start --speed=1.5 61.5000,8.4950 61.5080,8.5080 61.5160,8.5210

TEST_RUNNER_SCREENSHOT_DIR="$OUT" xcodebuild test \
  -project WhiteoutNavigator.xcodeproj -scheme WhiteoutNavigator \
  -destination "platform=iOS Simulator,id=$UDID" \
  -only-testing:WhiteoutNavigatorUITests/ReadmeScreenshots "$@"

# README size: 900 px high is plenty at the 220 px width the README shows.
for f in "$OUT"/*.png; do sips -Z 900 "$f" --out "$f" >/dev/null; done
ls "$OUT"
