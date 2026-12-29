#!/usr/bin/env python3
"""Language checks for Content/content.json, for the curriculum review gate.

Reports, it doesn't rewrite: a reviewer decides each case. Exit 0 unless --strict.
Checks: pressure or streak words, clinical or guaranteed-outcome claims, British "practise"
as a verb (the app's own copy), titles too long for the Climb card, and camp names.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FIELDS = ("title", "description", "gentle", "alternative", "proTip")
RULES = [
    ("pressure", r"\b(streaks?|must|fail(ed|ure|s)?|punish\w*|guilt\w*|lazy|weak(ness)?|should have)\b",
     "No pressure language: BoldShift has no streaks and no failure."),
    ("clinical", r"\b(cure[sd]?|treat(s|ment)?|diagnos\w*|disorder|therap(y|ist|eutic)|guarantee[sd]?)\b",
     "Skills practice, not therapy: no clinical or guaranteed-outcome claims."),
    ("spelling", r"\b(to|can|could|will|would|and|you|we|I|then|or)\s+practice\b",
     "British spelling: the verb is \"practise\" (the noun stays \"practice\")."),
    ("timing tag", r"\(\d+\s*(s|m|h|sec|min)\)", "Leftover timing note: say the time in the sentence or leave it out."),
]
TITLE_MAX = 30  # the Climb card shows the title on one line


def main() -> int:
    data = json.loads((ROOT / "Content/content.json").read_text())
    findings = []
    for path, items in [(path, items) for bank in ("challenges", "alternateChallenges") for path, items in data.get(bank, {}).items()]:
        for item in items:
            where = f"{path} step {item['day']} · exercise {item['id']}"
            for field in FIELDS:
                text = item.get(field) or ""
                for name, pattern, why in RULES:
                    for match in re.finditer(pattern, text, re.IGNORECASE):
                        findings.append(f"{where} · {field}: {name} \"{match.group(0)}\" — {why}")
            if len(item["title"]) > TITLE_MAX:
                findings.append(f"{where} · title: {len(item['title'])} characters (\"{item['title']}\") — over {TITLE_MAX}, may shrink on the Climb card.")
            for variant in ("gentle", "alternative"):
                if not item.get(variant):
                    findings.append(f"{where}: no {variant} version.")
    # The alternate bank was designed for variety: every new exercise needs a
    # specific tip, not the same safety reminder repeated 60 times. Existing
    # canonical copy is kept separately for its historical editorial review.
    seen_tips = {}
    for path, items in data.get("alternateChallenges", {}).items():
        for item in items:
            where = f"{path} step {item['day']} · exercise {item['id']}"
            tip = " ".join((item.get("proTip") or "").casefold().split())
            if not tip:
                findings.append(f"{where}: missing exercise-specific tip.")
            elif tip in seen_tips:
                findings.append(f"{where}: duplicates tip from {seen_tips[tip]}.")
            else:
                seen_tips[tip] = where
    # Steps for a real event are specific or they're nothing: words to say, two other
    # versions, and none of the hedges that make an instruction vague.
    for situation, climb in data.get("eventClimbs", {}).items():
        for item in climb["steps"] + [step for steps in climb["worries"].values() for step in steps]:
            where = f"{situation} climb · {item['id']}"
            for field in ("title", "description", "say", "gentle", "alternative"):
                text = item.get(field) or ""
                if not text.strip():
                    findings.append(f"{where}: no {field}.")
                for name, pattern, why in RULES + [("vague", r"\b(low-stakes|harmless|appropriate|if comfortable|willing|receptive)\b", "Say exactly what to do.")]:
                    for match in re.finditer(pattern, text, re.IGNORECASE):
                        findings.append(f"{where} · {field}: {name} \"{match.group(0)}\" — {why}")
            if len(item["title"]) > TITLE_MAX:
                findings.append(f"{where} · title: {len(item['title'])} characters — over {TITLE_MAX}.")
    for path, names in data["pathWeekNames"].items():
        for camp in range(1, 9):
            if not (names.get(str(camp)) or "").strip():
                findings.append(f"{path}: camp {camp} has no name.")
    for line in findings:
        print(line)
    print(f"{len(findings)} findings in Content/content.json")
    return 1 if findings and "--strict" in sys.argv else 0


if __name__ == "__main__":
    sys.exit(main())
