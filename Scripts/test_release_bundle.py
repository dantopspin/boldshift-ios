#!/usr/bin/env python3
"""Synthetic products prove the release gate fails closed before Xcode is available."""
import plistlib
import tempfile
import unittest
from pathlib import Path

from release_bundle import APP_ID, RESOURCES, ROOT, USAGE_DESCRIPTIONS, validate


class ReleaseBundleTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        root = Path(self.directory.name)
        self.app = root / "BoldShift.app"
        self.widget = self.app / "PlugIns" / "BoldShiftWidget.appex"
        self.widget.mkdir(parents=True)
        self.curriculum = ROOT / "Content/content.json"
        (self.app / "content.json").write_bytes(self.curriculum.read_bytes())
        for resource in RESOURCES:
            (self.app / resource).touch()
        (self.app / "PrivacyInfo.xcprivacy").write_bytes(
            (ROOT / "BoldShift/PrivacyInfo.xcprivacy").read_bytes())
        self.app_info = self.info(APP_ID, "BoldShift")
        self.app_info.update({key: "Usage explanation" for key in USAGE_DESCRIPTIONS})
        self.app_info.update(NSSupportsLiveActivities=True,
                             CFBundleURLTypes=[{"CFBundleURLSchemes": ["boldshift"]}])
        self.widget_info = self.info(APP_ID + ".widget", "BoldShiftWidget")
        self.widget_info["NSExtension"] = {"NSExtensionPointIdentifier": "com.apple.widgetkit-extension"}
        for bundle, info in [(self.app, self.app_info), (self.widget, self.widget_info)]:
            (bundle / info["CFBundleExecutable"]).touch()
            self.write_info(bundle, info)

    @staticmethod
    def info(identifier, executable):
        return {"CFBundleIdentifier": identifier, "CFBundleExecutable": executable,
                "CFBundleDisplayName": "BoldShift",
                "MinimumOSVersion": "18.0", "CFBundleSupportedPlatforms": ["iPhoneOS"],
                "CFBundleVersion": "1", "CFBundleShortVersionString": "0.1.0"}

    @staticmethod
    def write_info(bundle, info):
        (bundle / "Info.plist").write_bytes(plistlib.dumps(info, fmt=plistlib.FMT_BINARY))

    def assert_rejected(self, message):
        self.assertTrue(any(message in error for error in validate(self.app, self.curriculum)))

    def test_valid_bundle(self):
        self.assertEqual(validate(self.app, self.curriculum), [])

    def test_missing_font_license(self):
        (self.app / "Nunito-OFL.txt").unlink()
        self.assert_rejected("Required resource missing")

    def test_wrong_curriculum(self):
        (self.app / "content.json").write_text("{}")
        self.assert_rejected("differs from source")

    def test_dev_resources(self):
        for name in ("Test.storekit", "Reference", "UITests.xctest", "Fixtures"):
            with self.subTest(name=name):
                path = self.widget / name
                path.touch()
                self.assert_rejected(f"Development-only item in release: PlugIns/BoldShiftWidget.appex/{name}")
                path.unlink()

    def test_widget_missing(self):
        (self.widget / "Info.plist").unlink()
        self.assert_rejected("WidgetKit extension")

    def test_version_mismatch(self):
        self.widget_info["CFBundleVersion"] = "2"
        self.write_info(self.widget, self.widget_info)
        self.assert_rejected("App/widget version mismatch")

    def test_widget_without_a_name(self):
        del self.widget_info["CFBundleDisplayName"]
        self.write_info(self.widget, self.widget_info)
        self.assert_rejected("Unexpected display name: BoldShiftWidget.appex")

    def test_simulator_product(self):
        self.app_info["CFBundleSupportedPlatforms"] = ["iPhoneSimulator"]
        self.write_info(self.app, self.app_info)
        self.assert_rejected("Not an iPhoneOS device product")

    def test_unexpected_permission(self):
        self.app_info["NSLocationWhenInUseUsageDescription"] = "Location"
        self.write_info(self.app, self.app_info)
        self.assert_rejected("Permission usage descriptions")

    def test_missing_permission(self):
        del self.app_info["NSMicrophoneUsageDescription"]
        self.write_info(self.app, self.app_info)
        self.assert_rejected("Permission usage descriptions")

    def test_tracking_change(self):
        path = self.app / "PrivacyInfo.xcprivacy"
        privacy = plistlib.loads(path.read_bytes())
        privacy["NSPrivacyTracking"] = True
        path.write_bytes(plistlib.dumps(privacy))
        self.assert_rejected("Tracking declaration changed")

    def test_missing_privacy_manifest(self):
        (self.app / "PrivacyInfo.xcprivacy").unlink()
        self.assert_rejected("Missing or invalid plist")

    def test_deployment_target(self):
        self.app_info["MinimumOSVersion"] = "26.0"
        self.write_info(self.app, self.app_info)
        self.assert_rejected("Unexpected deployment target")

    def test_missing_executable(self):
        (self.app / "BoldShift").unlink()
        self.assert_rejected("Missing executable")


if __name__ == "__main__":
    unittest.main()
