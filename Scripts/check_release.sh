#!/bin/sh
# Build a fresh unsigned device product and inspect it; no signing or deployment.
set -eu
cd "$(dirname "$0")/.."
BUILD="$(mktemp -d "${TMPDIR:-/tmp}/boldshift-release.XXXXXX")"
trap 'rm -rf "$BUILD"' 0
trap 'exit 1' HUP INT TERM
python3 Scripts/test_release_bundle.py
xcodebuild -project BoldShift.xcodeproj -scheme BoldShift -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' -derivedDataPath "$BUILD" CODE_SIGNING_ALLOWED=NO build
python3 Scripts/release_bundle.py "$BUILD/Build/Products/Release-iphoneos/BoldShift.app"
