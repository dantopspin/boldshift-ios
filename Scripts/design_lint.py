#!/usr/bin/env python3
"""Dependency-free BoldShift SwiftUI guardrails, adapted from Koppi's design lint."""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
ROOTS = ("BoldShift", "BoldShiftWidget", "Sources")
RULES = [
    ("raw-color", r"Color\((?:red|hue|white):|UIColor\(|Color\.(?:red|blue|green|orange|yellow|pink|purple|gray|black|white)\b|foregroundStyle\(\.(?:red|blue|green|orange|yellow|pink|purple|gray|black|white)\)", "Palette.swift", "Use Palette or PathTheme."),
    ("raw-motion", r"\.spring\(|\.easeIn\b|\.easeInOut\b|\.easeOut\b|interactiveSpring|withAnimation\s*\{|withAnimation\(\.default|\.animation\(\.default", "Motion.swift", "Use Motion tokens."),
    ("raw-haptics", r"\.sensoryFeedback\(|UIImpactFeedbackGenerator|UINotificationFeedbackGenerator|CHHapticEngine", "Haptics.swift", "Use the centralized preference-aware haptic modifier."),
    ("raw-type", r"\.system\(size:|Font\.custom\(|\.font\(\.custom\(", "Typography.swift", "Use scalable Typography tokens."),
    ("raw-radius", r"cornerRadius:\s*\d|\.cornerRadius\(\d", "Metrics.swift", "Use Metrics."),
    ("raw-spacing", r"\bspacing:\s*-?[1-9]|\.padding\([^)]*(?<![\w.])[1-9]\d*|\.padding\((?:\.\w+)?\)|\b(?:Space|Inset)\.\w+\s*[-+/]\s*\d", "Metrics.swift", "Use Space (gaps, by relationship) or Inset (padding); no raw numbers or sums."),
    ("raw-elevation", r"\.shadow\(", "Components.swift", "Use .elevation(.rest/.raised/.floating) or .cardSurface()."),
    ("raw-stroke", r"\blineWidth:\s*(?:\w+\s*\?\s*)?\d+(?:\.\d+)?\s*(?:\)|:)(?!\s*\*)", "Metrics.swift", "Use Stroke (hairline, outline, selected)."),
    ("raw-pip-size", r"PipView\(size:\s*\d+(?:\.\d+)?\s*[,)]", "Metrics.swift", "Use PipSize."),
    ("raw-feel", r"\.haptic\(\.(?:selection|success|impact|warning|error)\b", "Haptics.swift", "Name the moment: .press, .choose, .commit, .finish or .finishSoftly."),
    ("raw-moment", r"reduceMotion \? Motion\.crossFade : Motion\.(?:snappy|smooth|celebrate)\b", "Motion.swift", "Use Motion.choose, .change or .finish(reduceMotion)."),
    ("raw-close", r"systemName: \"xmark\"", "Components.swift", "Use CloseButton."),
    ("private-sheet-chrome", r"\bUIDropShadowView\b|sheetPresentationController\?\.containerView", None, "Use native SwiftUI presentation APIs; do not mutate UIKit sheet chrome."),
    ("tap-gesture", r"\.onTapGesture\s*(?:\{|\()", None, "Use an accessible Button."),
    ("legacy-ui", r"\bNavigationView\b|\.foregroundColor\(|Task\.sleep\(nanoseconds:|DispatchQueue\.main\.asyncAfter", None, "Use modern SwiftUI or structured concurrency."),
    ("unsafe-numeric-motion", r"\.contentTransition\(\s*\.numericText\(", None, "Guard numeric transitions with Reduce Motion."),
    ("network", r"\bURLSession\b|\bURLRequest\b|\bNWConnection\b|\bNWPathMonitor\b|\bWebSocket", None, "BoldShift is local-only: no network calls (StoreKit is the one exception, through Apple)."),
    ("unsafe-transition", r"\.transition\((?!\s*\.opacity\s*\))(?!.*\breduceMotion\b)", None, "Provide a Reduce Motion branch.")
]
def lint_source(text, rel):
    problems = []
    for n, raw in enumerate(text.splitlines(), 1):
        line = raw.split("//", 1)[0]
        if "design-lint: ignore" in raw:
            if not re.search(r"//\s*design-lint: ignore\s+--\s+\S", raw):
                problems.append(f"{rel}:{n}: suppression requires a reason after --")
            continue
        for name, pattern, allowed, fix in RULES:
            if re.search(pattern, line) and not (allowed and rel == f"BoldShift/DesignSystem/{allowed}"):
                problems.append(f"{rel}:{n}: {name}: {fix}")
    return problems
def main():
    files = sorted(p for root in ROOTS for p in (ROOT / root).rglob("*.swift"))
    if not files:
        print("No app Swift sources found; design lint cannot verify a missing target.")
        return 1
    problems = [error for p in files for error in lint_source(p.read_text(), p.relative_to(ROOT).as_posix())]
    for error in problems:
        print(error)
    print(f"{len(problems)} problems in {len(files)} Swift files")
    return int(bool(problems))
if __name__ == "__main__":
    sys.exit(main())
