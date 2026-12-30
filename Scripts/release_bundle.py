#!/usr/bin/env python3
"""Verify the unsigned iPhoneOS Release product, not merely target membership."""
import plistlib
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APP_ID = "com.dantopspin.boldshift"
USAGE_DESCRIPTIONS = {
    "NSFaceIDUsageDescription", "NSCameraUsageDescription",
    "NSMicrophoneUsageDescription", "NSSpeechRecognitionUsageDescription",
}
RESOURCES = (
    "Assets.car", "BricolageGrotesque.ttf", "NunitoSans.ttf",
    "Bricolage-OFL.txt", "Nunito-OFL.txt",
)


def validate(app: Path, curriculum: Path) -> list[str]:
    errors = []

    def require(condition, message):
        if not condition:
            errors.append(message)

    def read_plist(path):
        try:
            with path.open("rb") as file:
                value = plistlib.load(file)
            if isinstance(value, dict):
                return value
        except (OSError, ValueError, plistlib.InvalidFileException):
            pass
        errors.append(f"Missing or invalid plist: {path.name} in {path.parent.name}")
        return {}

    def bundle_info(bundle, identifier):
        info = read_plist(bundle / "Info.plist")
        require(info.get("CFBundleIdentifier") == identifier,
                f"Unexpected bundle identifier: {bundle.name}")
        require(info.get("MinimumOSVersion") == "18.0",
                f"Unexpected deployment target: {bundle.name}")
        require(info.get("CFBundleSupportedPlatforms") == ["iPhoneOS"],
                f"Not an iPhoneOS device product: {bundle.name}")
        # App Store Connect refuses an upload without it, for the widget too.
        require(info.get("CFBundleDisplayName") == "BoldShift",
                f"Unexpected display name: {bundle.name}")
        executable = info.get("CFBundleExecutable")
        require(isinstance(executable, str) and Path(executable).name == executable
                and (bundle / executable).is_file(),
                f"Missing executable: {bundle.name}")
        return info

    if not app.is_dir():
        return ["Release app bundle not found"]
    info = bundle_info(app, APP_ID)
    descriptions = {key for key in info if key.endswith("UsageDescription")}
    require(descriptions == USAGE_DESCRIPTIONS and all(
        isinstance(info.get(key), str) and info[key].strip() for key in USAGE_DESCRIPTIONS
    ), "Permission usage descriptions changed or are missing")
    require(info.get("NSSupportsLiveActivities") is True, "Live Activity support missing")
    schemes = [scheme for entry in info.get("CFBundleURLTypes", [])
               if isinstance(entry, dict) for scheme in entry.get("CFBundleURLSchemes", [])]
    require("boldshift" in schemes, "BoldShift deep-link scheme missing")

    for name in RESOURCES:
        require((app / name).is_file(), f"Required resource missing: {name}")
    try:
        require((app / "content.json").read_bytes() == curriculum.read_bytes(),
                "Bundled curriculum differs from source")
    except OSError:
        errors.append("Bundled or source curriculum missing")

    privacy = read_plist(app / "PrivacyInfo.xcprivacy")
    require(privacy.get("NSPrivacyTracking") is False, "Tracking declaration changed")
    require(privacy.get("NSPrivacyTrackingDomains") == [], "Tracking domains changed")
    require(privacy.get("NSPrivacyCollectedDataTypes") == [], "Collected-data declaration changed")
    accessed = privacy.get("NSPrivacyAccessedAPITypes")
    expected = {
        ("NSPrivacyAccessedAPICategoryUserDefaults", ("CA92.1",)),
        ("NSPrivacyAccessedAPICategoryFileTimestamp", ("C617.1",)),
    }
    try:
        actual = {(entry["NSPrivacyAccessedAPIType"], tuple(entry["NSPrivacyAccessedAPITypeReasons"]))
                  for entry in accessed}
        require(actual == expected and len(accessed) == len(expected),
                "Required-reason API declaration changed")
    except (TypeError, KeyError, ValueError):
        errors.append("Invalid required-reason API declaration")

    widget = app / "PlugIns" / "BoldShiftWidget.appex"
    widget_info = bundle_info(widget, APP_ID + ".widget")
    extension = widget_info.get("NSExtension", {})
    require(isinstance(extension, dict) and
            extension.get("NSExtensionPointIdentifier") == "com.apple.widgetkit-extension",
            "WidgetKit extension missing or misconfigured")
    for key in ("CFBundleVersion", "CFBundleShortVersionString"):
        require(bool(info.get(key)) and info.get(key) == widget_info.get(key),
                f"App/widget version mismatch: {key}")

    for item in app.rglob("*"):
        if (item.suffix.lower() in {".storekit", ".xctest", ".xcresult"}
                or item.name.lower() in {"reference", "kavsoft", "boldshiftuitests", "tests", "fixtures"}):
            errors.append(f"Development-only item in release: {item.relative_to(app)}")
    return errors


def main():
    if len(sys.argv) != 2:
        print("Usage: python3 Scripts/release_bundle.py <path/to/BoldShift.app>", file=sys.stderr)
        return 2
    errors = validate(Path(sys.argv[1]), ROOT / "Content/content.json")
    for error in errors:
        print(error, file=sys.stderr)
    if errors:
        return 1
    print("Release bundle verified: app, widget, curriculum, assets, fonts, privacy and test-resource exclusions.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
