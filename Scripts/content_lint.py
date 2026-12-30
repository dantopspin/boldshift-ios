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
    ("timing tag", r"\(\d+(?:\s*[–-]\s*\d+)?\s*(s|m|h|sec|min)\)", "Leftover timing note: say the time in the sentence or leave it out."),
]
SKILLS = set(re.findall(r"\w+", " ".join(re.findall(r"^    case (.+)$",  # Skill in the core
    (ROOT / "Sources/BoldShiftCore/Learning.swift").read_text().split("public enum Skill")[1].split("}")[0], re.MULTILINE))))
# As much as fits on a lesson's three pages without crowding a small iPhone.
LESSON_MAX = {"idea": 43, "more": 92, "prompt": 56, "why": 40, "because": 95}
SCENES = {"notice", "ask", "talk", "speak", "decline", "call", "message"}  # TaskScene in the core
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
            if item.get("scene") not in SCENES:
                findings.append(f"{where}: scene {item.get('scene')!r} isn't one of {', '.join(sorted(SCENES))}.")
            if item.get("skill") not in SKILLS:
                findings.append(f"{where}: skill {item.get('skill')!r} isn't one of the {len(SKILLS)} skills.")
            for variant in ("gentle", "alternative"):
                if not item.get(variant):
                    findings.append(f"{where}: no {variant} version.")
    # Both banks have been editorially refined. Prevent exact repetition and
    # missing items across paths, not just in the alternate bank.
    seen = {field: {} for field in FIELDS}
    ids = set()
    for bank in ("challenges", "alternateChallenges"):
        for path, items in data.get(bank, {}).items():
            if len(items) != 60 or {item["day"] for item in items} != set(range(1, 61)):
                findings.append(f"{bank} {path}: expected one exercise for each of 60 days.")
            for item in items:
                where = f"{path} step {item['day']} · exercise {item['id']}"
                if item["id"] in ids:
                    findings.append(f"{where}: duplicate exercise ID.")
                ids.add(item["id"])
                for field in FIELDS:
                    normalized = " ".join((item.get(field) or "").casefold().split())
                    if not normalized:
                        findings.append(f"{where}: missing {field}.")
                    elif normalized in seen[field]:
                        findings.append(f"{where}: duplicates {field} from {seen[field][normalized]}.")
                    else:
                        seen[field][normalized] = where
    # Every step of every path offers two kinds of exercise (DESIGN.md 10.1a).
    kinds = {(path, item["day"]): item.get("scene") for path, items in data.get("challenges", {}).items() for item in items}
    for path, items in data.get("alternateChallenges", {}).items():
        for item in items:
            if item.get("scene") == kinds.get((path, item["day"])):
                findings.append(f"{path} step {item['day']}: both exercises are \"{item.get('scene')}\", so there's no real choice.")
    if len(ids) != 360:
        findings.append(f"Expected 360 unique exercises; found {len(ids)}.")
    # Steps for a real event are specific or they're nothing: words to say, two other
    # versions, and none of the hedges that make an instruction vague.
    event_paths = {"presentation": "speaking", "interview": "speaking", "conversation": "introvert",
                   "boundary": "assertiveness", "group": "speaking"}
    event_banks = data.get("eventClimbs", {})
    if set(event_banks) != set(event_paths):
        findings.append("Expected all five authored event climbs.")
    event_seen = {field: {} for field in ("title", "description", "gentle", "alternative")}
    for situation, climb in event_banks.items():
        if climb["path"] != event_paths.get(situation):
            findings.append(f"{situation} climb: path does not match the event.")
        steps = climb["steps"]
        worries = climb["worries"]
        if len(steps) != 9 or set(worries) != {"forgetting", "shaking", "judged", "questions"} or any(len(group) != 3 for group in worries.values()):
            findings.append(f"{situation} climb: expected nine core steps and four three-step worry groups.")
        all_steps = steps + [step for group in worries.values() for step in group]
        # The original presentation deliberately repeats its opening in two rehearsals.
        expected_openings = {2001, 2007, 2013} if situation == "presentation" else {steps[0]["id"]} if steps else set()
        if {item["id"] for item in all_steps if item.get("opensWithLine")} != expected_openings:
            findings.append(f"{situation} climb: opening-line reuse does not match the authored rehearsal plan.")
        for item in all_steps:
            where = f"{situation} climb · {item['id']}"
            if item["id"] in ids:
                findings.append(f"{where}: duplicate exercise ID.")
            ids.add(item["id"])
            if item.get("skill") not in SKILLS:
                findings.append(f"{where}: skill {item.get('skill')!r} isn't one of the {len(SKILLS)} skills.")
            for field in ("title", "description", "say", "gentle", "alternative"):
                text = item.get(field) or ""
                if not text.strip():
                    findings.append(f"{where}: no {field}.")
                if field in event_seen:
                    normalized = " ".join(text.casefold().split())
                    if normalized in event_seen[field]:
                        findings.append(f"{where}: duplicates {field} from {event_seen[field][normalized]}.")
                    else:
                        event_seen[field][normalized] = where
                for name, pattern, why in RULES + [("vague", r"\b(low-stakes|harmless|appropriate|if comfortable|willing|receptive)\b", "Say exactly what to do.")]:
                    for match in re.finditer(pattern, text, re.IGNORECASE):
                        findings.append(f"{where} · {field}: {name} \"{match.group(0)}\" — {why}")
            if len(item["title"]) > TITLE_MAX:
                findings.append(f"{where} · title: {len(item['title'])} characters — over {TITLE_MAX}.")
    if len(ids) != 465:
        findings.append(f"Expected 465 unique exercises including events; found {len(ids)}.")
    # The first step for each answer in setup: said aloud right there, then two named days.
    first_steps = data.get("firstSteps", [])
    if sorted(item["situation"] for item in first_steps) != sorted([*event_paths, "call"]):
        findings.append("Expected one first step for each of the six situations.")
    everyday = {item["id"]: (path, item["day"]) for bank in ("challenges", "alternateChallenges")
                for path, items in data.get(bank, {}).items() for item in items}
    for first in first_steps:
        step = first["step"]
        where = f"first step · {first['situation']} · {step['id']}"
        if step["id"] in ids:
            findings.append(f"{where}: duplicate exercise ID.")
        ids.add(step["id"])
        if step["day"] != 1 or [everyday.get(id) for id in first["next"]] != [(step["path"], 2), (step["path"], 3)]:
            findings.append(f"{where}: expected step 1, then exercises for steps 2 and 3 on the same path.")
        if step.get("skill") not in SKILLS or step.get("scene") not in SCENES:
            findings.append(f"{where}: unknown skill or scene.")
        if len(step["title"]) > TITLE_MAX:
            findings.append(f"{where} · title: {len(step['title'])} characters, over {TITLE_MAX}.")
        for field, text in [(field, step.get(field) or "") for field in FIELDS] + [("did", first["did"]), ("because", first["because"])]:
            if not text.strip():
                findings.append(f"{where}: no {field}.")
            for name, pattern, why in RULES:
                for match in re.finditer(pattern, text, re.IGNORECASE):
                    findings.append(f"{where} · {field}: {name} \"{match.group(0)}\" — {why}")
    if len(ids) != 471:
        findings.append(f"Expected 471 exercises including events and first steps; found {len(ids)}.")
    # Context describes the exercise, not a difficulty rating or a claim about the person.
    contexts = data.get("practiceContexts", {})
    if set(contexts) != {str(id) for id in ids}:
        findings.append("Expected a practice context for every exercise ID, with no extras.")
    for key, values in contexts.items():
        if not isinstance(values, dict) or set(values) != {"standard", "gentle", "alternative"} or any(value not in {"interaction", "privatePractice", "preparation", "general"} for value in values.values()):
            findings.append(f"Exercise {key}: expected a valid context for each version.")
    # Teach the first week and return for three later checkpoints. Both options in each slot have a lesson.
    lessons = data.get("lessons", {})
    lesson_days = set(range(1, 8)) | {8, 14, 21}
    planned = {str(item["id"]) for bank in ("challenges", "alternateChallenges")
               for items in data.get(bank, {}).values() for item in items if item["day"] in lesson_days} | {str(first["step"]["id"]) for first in first_steps}
    for missing in sorted(planned ^ set(lessons)):
        findings.append(f"lesson {missing}: the teaching checkpoints and their lessons don't match.")
    ideas = {}
    for key, lesson in lessons.items():
        where = f"lesson {key}"
        for field, limit in LESSON_MAX.items():
            text = lesson.get(field) or ""
            if not text.strip() or len(text) > limit:
                findings.append(f"{where} · {field}: {len(text)} characters, expected 1 to {limit}.")
        for field in ("idea", "why"):
            other = ideas.setdefault((lesson.get(field) or "").casefold(), key)
            if other != key:
                findings.append(f"{where} · {field}: repeats lesson {other}.")
        choices = lesson.get("choices", [])
        if len(choices) != 3 or len({choice["text"] for choice in choices}) != 3:
            findings.append(f"{where}: expected three different choices.")
        texts = [lesson.get(field) or "" for field in LESSON_MAX] + [choice[part] for choice in choices for part in ("text", "reply")]
        for text in texts:
            for name, pattern, why in RULES + [("graded", r"\b(wrong|right answer|well done|good answer|good job)\b", "No choice is better than another.")]:
                for match in re.finditer(pattern, text, re.IGNORECASE):
                    findings.append(f"{where}: {name} \"{match.group(0)}\" — {why}")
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
