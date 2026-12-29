#!/bin/sh
# Opt-in Debug simulator performance trends. Separate from functional CI.
# BOLDSHIFT_DESTINATION='platform=iOS Simulator,id=<UDID>' overrides the default.
# xcresult must not already exist; keep each run as a comparably configured baseline.
set -eu
cd "$(dirname "$0")/.."
DEST="${BOLDSHIFT_DESTINATION:-platform=iOS Simulator,name=iPhone 17 Pro}"
RESULT="${BOLDSHIFT_PERF_RESULT:-build/Performance-$(date +%Y%m%d-%H%M%S).xcresult}"
mkdir -p "$(dirname "$RESULT")"
if [ -e "$RESULT" ]; then
  echo "Result bundle already exists: $RESULT" >&2
  exit 1
fi
xcodebuild -project BoldShift.xcodeproj -scheme BoldShift -configuration Debug \
  -destination "$DEST" -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO \
  -resultBundlePath "$RESULT" -only-testing:BoldShiftUITests/BoldShiftPerformanceTests test
printf '\nPerformance result: %s\n' "$RESULT"
