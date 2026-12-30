#!/bin/sh
# Takes new pictures for ScreenPictureTests on one simulator. Look at each before committing it.
set -eu
[ $# = 1 ] || { echo "usage: record_screens.sh <simulator id>" >&2; exit 2; }
cd "$(dirname "$0")/.."
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
TEST_RUNNER_RECORD_SCREENS=1 xcodebuild test -project BoldShift.xcodeproj -scheme BoldShift -destination "platform=iOS Simulator,id=$1" \
  -derivedDataPath "${DERIVED_DATA:-$work/dd}" -jobs 3 -parallel-testing-enabled NO -resultBundlePath "$work/r.xcresult" \
  -only-testing:BoldShiftUITests/ScreenPictureTests > "$work/log" 2>&1 || { grep -E "error:" "$work/log"; exit 1; }
xcrun xcresulttool export attachments --path "$work/r.xcresult" --output-path "$work/out" > /dev/null
python3 - "$work/out" <<'P'
import json, pathlib, shutil, sys
out = pathlib.Path(sys.argv[1])
for test in json.loads((out / "manifest.json").read_text()):
    for item in test["attachments"]:
        name = item["suggestedHumanReadableName"].split("_0_")[0]
        if name.startswith("folder-"): folder = pathlib.Path("BoldShiftUITests/ScreenPictures") / name[7:]
folder.mkdir(parents=True, exist_ok=True)
for test in json.loads((out / "manifest.json").read_text()):
    for item in test["attachments"]:
        name = item["suggestedHumanReadableName"].split("_0_")[0]
        if name.startswith("record-"): shutil.copy(out / item["exportedFileName"], folder / f"{name[7:]}.png"); print(folder / f"{name[7:]}.png")
P
