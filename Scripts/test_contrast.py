#!/usr/bin/env python3
"""Check contrast on the actual Swift palette tokens, not separate fixtures."""
import re
import unittest
from pathlib import Path

DESIGN = Path(__file__).resolve().parents[1] / "BoldShift/DesignSystem"
SOURCE = "".join((DESIGN / name).read_text() for name in ("Palette.swift", "PathPalette.swift"))
METRICS = (DESIGN / "Metrics.swift").read_text()
NIGHT = False  # set by `NightContrastTests`, which runs every check on the night values
VALUE = r"color\(0x([A-Fa-f0-9]{6})(?:, night: 0x([A-Fa-f0-9]{6}))?\)"
def pick(day, night):
    return int(night if NIGHT and night else day, 16)
def color(name):
    match = re.search(r"static let " + name + " = " + VALUE, SOURCE)
    if not match:
        raise AssertionError(f"Missing palette token: {name}")
    return pick(match[1], match[2])
def paths(function):
    body = SOURCE.split(f"static func {function}(for path: Path) -> Color", 1)[1].split("    }\n", 1)[0]
    return {key: pick(day, night) for key, day, night in re.findall(r"case \.(\w+): " + VALUE, body)}
def lum(rgb):
    channels = [(rgb >> shift & 255) / 255 for shift in (16, 8, 0)]
    linear = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in channels]
    return sum(a*b for a,b in zip(linear, (.2126, .7152, .0722)))
def contrast(a, b):
    x, y = sorted([lum(a), lum(b)])
    return (y + .05) / (x + .05)
def blend(fg, bg, opacity):
    return sum(round(((fg >> shift) & 255) * opacity + ((bg >> shift) & 255) * (1-opacity)) << shift
               for shift in (16, 8, 0))

class ContrastTests(unittest.TestCase):
    def test_text_surfaces(self):
        for fg in ("ink", "inkSecondary"):
            for bg in ("card", "ground", "cardMuted"):
                self.assertGreaterEqual(contrast(color(fg), color(bg)), 4.5, (fg, bg))
    def test_path_action(self):
        actions = paths("action")
        self.assertEqual(set(actions), {"social", "speaking", "assertiveness"})
        self.assertEqual(set(paths("accent")), set(actions))
        for key, value in actions.items():
            self.assertGreaterEqual(contrast(value, color("onAction")), 4.5, key)
    def test_path_words(self):
        for key, value in paths("accent").items():
            for surface in ("card", "ground"):
                self.assertGreaterEqual(contrast(value, color(surface)), 4.5, (key, surface))
    def test_reduced_motion_pressed_primary(self):
        match = re.search(r"static let pressedOpacity: Double = ([0-9.]+)", METRICS)
        self.assertIsNotNone(match, "Missing actual pressed-opacity token")
        opacity = float(match[1])
        self.assertLess(opacity, 1)
        self.assertGreater(opacity, 0)
        for path, fill in paths("action").items():
            for surface in ("card", "ground", "cardMuted", "control"):
                background = color(surface)
                self.assertGreaterEqual(
                    contrast(blend(color("onAction"), background, opacity),
                             blend(fill, background, opacity)), 4.5, (path, surface))
    def test_calendar_date_text(self):
        for path, tint in paths("tint").items():
            self.assertGreaterEqual(contrast(paths("accent")[path], tint), 4.5, path)
            self.assertGreaterEqual(contrast(color("inkSecondary"), tint), 4.5, path)
        self.assertGreaterEqual(contrast(color("inkSecondary"), color("card")), 4.5)
    def test_controls_stand_out(self):
        # A button must be visible as a shape on the page and on a card, not only by its words.
        fills = {"control": color("control"), **paths("track")}
        for name, fill in fills.items():
            for surface in ("ground", "card"):
                self.assertGreaterEqual(contrast(fill, color(surface)), 1.15, (name, surface))
        for path, fill in paths("track").items():
            self.assertGreaterEqual(contrast(paths("onTrack")[path], fill), 4.5, path)
        for text in ("ink", "inkSecondary"):
            self.assertGreaterEqual(contrast(color(text), color("control")), 4.5, text)
    def test_widget_words(self):
        for words in ("ink", "inkSecondary", "goldText"):
            for surface in ("skyTop", "widgetSky", "goldTint", "card"):
                self.assertGreaterEqual(contrast(color(words), color(surface)), 4.5, (words, surface))
    def test_semantic_colors(self):
        self.assertGreaterEqual(contrast(color("onGold"), color("gold")), 4.5)
        self.assertGreaterEqual(contrast(color("goldText"), color("goldTint")), 4.5)
        for text in ("emberText", "destructiveText", "goldText"):
            self.assertGreaterEqual(contrast(color(text), color("card")), 4.5, text)
        for fill in ("destructive", "panel", "activityGround"):
            self.assertGreaterEqual(contrast(color("onAction"), color(fill)), 4.5, fill)
class NightContrastTests(ContrastTests):
    """The same promises in dark mode."""
    def setUp(self):
        global NIGHT
        NIGHT = True
    def tearDown(self):
        global NIGHT
        NIGHT = False
    def test_night_values_are_dark(self):
        for surface in ("ground", "card", "skyTop"):
            self.assertLess(lum(color(surface)), 0.03, surface)
    def test_stone_numbers(self):
        self.assertGreaterEqual(contrast(color("onAction"), color("stone")), 4.5)
if __name__ == "__main__":
    unittest.main()
