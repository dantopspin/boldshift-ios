import unittest
from design_lint import lint_source

class LintTests(unittest.TestCase):
    def test_raw_color(self):
        self.assertTrue(lint_source("let c = Color.blue", "BoldShift/Features/Climb.swift"))
    def test_token_definition(self):
        self.assertFalse(lint_source("let c = Color(red: 0, green: 0, blue: 0)", "BoldShift/DesignSystem/Palette.swift"))
    def test_reason_required(self):
        self.assertTrue(lint_source("Color.blue // design-lint: ignore", "BoldShift/App.swift"))
    def test_reasoned_exception(self):
        self.assertFalse(lint_source("Color.blue // design-lint: ignore -- system example", "BoldShift/App.swift"))
    def test_reduce_motion(self):
        self.assertFalse(lint_source(".transition(reduceMotion ? .opacity : .scale)", "BoldShift/App.swift"))
        self.assertTrue(lint_source(".transition(.scale)", "BoldShift/App.swift"))
    def test_private_sheet_chrome(self):
        self.assertTrue(lint_source('if String(describing: type(of: current)) == "UIDropShadowView" {', "BoldShift/Features/Sheet.swift"))
        self.assertTrue(lint_source("let container = controller.sheetPresentationController?.containerView", "BoldShift/Features/Sheet.swift"))
        self.assertFalse(lint_source(".presentationCornerRadius(Metrics.trayRadius)", "BoldShift/Features/Sheet.swift"))
    def test_raw_haptics(self):
        self.assertTrue(lint_source(".sensoryFeedback(.success, trigger: done)", "BoldShift/App.swift"))
    def test_network(self):
        self.assertTrue(lint_source("let (data, _) = try await URLSession.shared.data(from: url)", "Sources/BoldShiftCore/Sync.swift"))
        self.assertFalse(lint_source("Link(\"Terms\", destination: termsURL)", "BoldShift/PurchaseManager.swift"))
    def test_raw_spacing(self):
        for bad in ("VStack(spacing: 14) {", ".padding(.top, 6)", ".padding(10)", ".padding(x ? 0 : -7)", ".padding()", ".padding(.horizontal)", "spacing: Space.beside + 2"):
            self.assertTrue(lint_source(bad, "BoldShift/App.swift"), bad)
        for good in ("VStack(spacing: 0) {", "HStack(spacing: Space.close) {", ".padding(.top, Space.peer)", ".padding(.vertical, big ? 0 : -Space.close)", "width - Inset.page * 2"):
            self.assertFalse(lint_source(good, "BoldShift/App.swift"), good)
    def test_shared_patterns(self):
        for bad in (".shadow(color: Palette.ink.opacity(0.1), radius: 4)", ".strokeBorder(Palette.hairline, lineWidth: 1.5)", "strokeBorder(a, lineWidth: on ? 2.5 : 1)",
                    "PipView(size: 60, glow: false)", ".haptic(.selection, trigger: a)", "withAnimation(reduceMotion ? Motion.crossFade : Motion.smooth) {", 'Image(systemName: "xmark")'):
            self.assertTrue(lint_source(bad, "BoldShift/App.swift"), bad)
        for good in (".elevation(.raised)", ".strokeBorder(Palette.hairline, lineWidth: Stroke.hairline)", "StrokeStyle(lineWidth: 2 * s)", "PipView(size: 58 * s, glow: false)",
                     "PipView(size: PipSize.small)", ".haptic(.choose, trigger: a)", "withAnimation(Motion.change(reduceMotion)) {"):
            self.assertFalse(lint_source(good, "BoldShift/App.swift"), good)
if __name__ == "__main__":
    unittest.main()
