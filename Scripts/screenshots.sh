#!/bin/sh
# App Store screenshots from the Debug launch states, with a clean status bar.
#   Scripts/screenshots.sh <simulator UDID> [output folder]
# Install a Debug build on that simulator first. Uses -seed and -tab (Debug only), and
# -freeTier so a leftover test purchase can't change what's shown. App Store sizes: use an
# iPhone Pro Max simulator for 6.9" (1320 × 2868).
set -e
DEVICE="${1:?Give a simulator UDID (xcrun simctl list devices)}"
OUT="${2:-screenshots}"
BUNDLE=com.dantopspin.boldshift
mkdir -p "$OUT"
xcrun simctl boot "$DEVICE" 2>/dev/null || true
xcrun simctl status_bar "$DEVICE" override --time 9:41 --batteryState charged --batteryLevel 100 \
  --cellularMode active --cellularBars 4 --wifiBars 3

shot() { # name, then launch arguments
  name="$1"; shift
  xcrun simctl terminate "$DEVICE" "$BUNDLE" 2>/dev/null || true
  xcrun simctl launch "$DEVICE" "$BUNDLE" -freeTier "$@" >/dev/null
  sleep 6
  xcrun simctl io "$DEVICE" screenshot "$OUT/$name.png" >/dev/null 2>&1
  echo "$OUT/$name.png"
}

shot 01-welcome      -seed fresh
shot 02-climb        -seed ready
shot 03-camp1        -seed campLimit
shot 04-welcome-back -seed welcomeBack
shot 05-practice     -seed ready -tab practice
shot 06-growth       -seed summit -tab growth
shot 07-summit       -seed summit
shot 08-you          -seed ready -tab you

xcrun simctl status_bar "$DEVICE" clear
