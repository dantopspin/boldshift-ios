#!/bin/sh
# Every pre-commit check in one command (the "repo contract", like daypage's `make doctor`).
#   Scripts/check.sh           lint, lint tests, contrast, core tests, app build
#   Scripts/check.sh --audit   also the accessibility audit on a simulator
# BOLDSHIFT_SIMULATOR overrides the simulator name (default: iPhone 17 Pro);
# BOLDSHIFT_DESTINATION overrides the whole destination, e.g. "id=<UDID>" when names repeat.
set -e
cd "$(dirname "$0")/.."
SIM="${BOLDSHIFT_SIMULATOR:-iPhone 17 Pro}"
DEST="${BOLDSHIFT_DESTINATION:-platform=iOS Simulator,name=$SIM}"

step() { printf '\n== %s\n' "$1"; }

step "Design lint"
python3 Scripts/design_lint.py
step "Lint tests"
(cd Scripts && python3 test_design_lint.py)
step "Content language (report)"
python3 Scripts/content_lint.py | tail -1
step "Contrast"
python3 Scripts/test_contrast.py
step "Core tests"
swift test 2>&1 | tail -1
step "App build"
xcodebuild -project BoldShift.xcodeproj -scheme BoldShift -configuration Debug -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build -quiet
echo "BUILD SUCCEEDED"
if [ "$1" = "--audit" ]; then
  step "Accessibility audit ($DEST)"
  xcodebuild test -project BoldShift.xcodeproj -scheme BoldShift \
    -destination "$DEST" CODE_SIGNING_ALLOWED=NO -quiet
  echo "AUDIT PASSED"
fi
printf '\nAll checks passed.\n'
