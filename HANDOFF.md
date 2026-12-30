# Handoff: design/final-screens (updated 2026-12-15)

Newest: `docs/DEC30_LEARNING_HANDOFF.md` (2026-12-30: lessons, skills, repeat events). What follows is older.

Branch `design/final-screens`, fast-forwarded into `main` on every push. Claude builds UI here; ChatGPT owns the backend on `feat/product-foundation`. Commits carry `[skip ci]`. Mockups: the "BoldShift final screens" canvas artifact (boards 1–36).

Before finishing any change: `Scripts/check.sh` (lint, lint tests, content lint, contrast, `swift test` with 69 tests, and the app build); add `--audit` for the accessibility audit (11 screens and the six step-flow pages), and set `BOLDSHIFT_DESTINATION="id=<UDID>"` to pick a simulator.

`check.sh --audit` passed on 2026-12-15 after the step flows. The audit now also walks both flows (`testStepFlows`: six pages, the slide included).

## Built and checked on the simulator

- Onboarding (welcome, path, Pip's reply, situation, time, reveal); Climb trail with sparks, camp chips, Pip bubble, road glide, three landscapes by camp.
- Step sheet, completion card with rating and note, tomorrow card, first spark, camp guide, coach marks.
- Practice, rehearsal engine UI (choose, feedback sheet, private practice, done, leave tray), Growth, journal with filters and "Try gently" revisits.
- You, paywall (plans only show with StoreKit products), reminders primer, privacy lock, hold-to-erase, support tray, toasts above sheets.
- Moments: Pip's six expressions (rehearsal follows the engine's expression), Camp 1 reached at the free limit, welcome back after a break, summit celebration.
- Start and finish flows (`StepFlow.swift`): slide to start; rating → photo and note → success. Checked: photo from the library, the note, the keyboard, confetti, the "Too hard" glow, the camp moment with the quoted note, journal and Growth prints, the Sounds toggle.

Testing a state: launch a Debug build with `-seed campLimit` (or `fresh`, `ready`, `campEve`, `welcomeBack`, `summit`, `recovery`; add `-freeTier` or `-tab practice|growth|you`); see README › Testing a moment. Purchases: run from Xcode, which loads `BoldShift.storekit`. Checked 2026-12-15: plans load, buying Lifetime works, and the sheet then confirms ("You're on BoldShift Pro."). Pro owners get a "BoldShift Pro · Active" row in You that opens it (Manage, Restore).

## Built, not yet seen running

- Forest landscape (camps 4–6), the road glide on a new day, camp fireworks after step 7, the summit opening by itself after step 60, rehearsal faces past the first line.
- Largest text size (AX5) and Reduce Motion on the new moments and the step flows.
- The gentle-version success (small burst), and the sounds heard on a device (the simulator check only confirmed all four load).
- On a real phone only: dictation, Face ID lock, notifications, Siri shortcut, StoreKit sandbox purchase and restore, "Take photo" (camera).

## Not built

- 22 comfort check-in and 23 speaking out loud: wait for the backend.
- 26 widget offer: needs a widget extension target (shared with the Live Activity below).
- Numbered checklist in private practice: needs content.

## Dynamic Island: proposed use cases (Apple's ActivityKit, not a fake island)

Needs one widget extension target, which also hosts the Home Screen widget (26). Local only: the app starts, updates and ends the activity itself; no push server. Opt-in the first time, never about streaks, and it always ends on its own.

1. **Today's step, in your pocket.** When you start a step ("I'll try it today"), the island shows Pip and the step's short title. Expanded: the step, the version (gentle/standard), and an **I did it** button (App Intent) that records it without opening the app. Ends when done, when you stop it, or at midnight. Lock Screen shows the same card. Highest value: the real-world moment happens away from the app.
2. **Your line, before the moment.** After a rehearsal, "Take this with me" pins the reply you chose ("Hi! How has your day been?") as a Live Activity for the next hour: a quiet cue card on the Lock Screen and island. Ends by itself after an hour.
3. **Timed steps.** Steps with a duration ("stay in the conversation for 2 minutes") show a countdown in the compact island (`Text(timerInterval:)`), with Pip resting at the end, never a failure state.

Compact: Pip's flame glyph left, a short label or timer right. Minimal: the flame. Colours from `Palette`; it must read in both light and dark Lock Screens.

## Product experience audit (Batch B areas), from what was seen on the simulator

Findings only; nothing here is fixed yet. P0 first.

**P0 · Error and recovery states.** Recovery screen fixed 2026-12-15: Pip, "Your progress is safe", Try again, a backup card, erase as a quiet link behind the hold. Still to do: the paywall's "Plans are currently unavailable" state.

**P0 · Visual hierarchy on Climb.** Fixed 2026-12-15: the camp chip shows only when the camp is one or two stops away, and replaces the Next chip when both name the same stop. At accessibility text sizes the trail's chips and bubble are hidden (the header and card need the room); the sparks tally stays.

**P0 · Presentation consistency.** Fixed 2026-12-15 (checked in code, not on screen): tips only show for the state Climb was opened in; starting, finishing or changing a step holds them until the next visit. Still to check: summit, first spark, paywall and step sheet enter the same way.

**P0 · Safe areas and keyboard.** At the largest text size the Climb title sits close to the status bar. The note editor with the keyboard and the dictation button up hasn't been checked on a small phone (iPhone SE size).

**P1 · Accessibility and Dynamic Type.** Checked at the largest size on 2026-12-15 and fixed: Climb, Practice (one-column grid, suggested card capped as a card), Growth (stacked stats, calendar header and grid), You (Pro card, path rows); wrapped row labels stay left-aligned. Still to check: the step sheet, rehearsal, paywall, journal and VoiceOver order on the trail.

**P0 · Settings gap.** Fixed 2026-12-15. Correction: You always had a Paths section for switching paths; only Daily time was missing. It is now in You › Preferences, and it lasts: 2 minutes keeps suggesting the gentle version of every step (core `recommendation`, test `dailyTimeIsALastingDefault`). The reveal says both can be changed in You.

**P1 · Localization and text overflow.** All copy goes through localized strings, but long eyebrows ("CAMP 1 REACHED · 7 STEPS OF COURAGE") already wrap in English; German and French will be about 30% longer. Check chips (Next, camp, sparks) with a pseudo-language.

**P1 · Redundant UI.** Fixed: the summit card now reads "All 8 camps · Step 60" under the "Summit reached" header.

**Fine as is:** choice load (welcome back offers one recommended action plus "See versions"), motion (every new transition has a Reduce Motion branch), component consistency (one button and card system).

## For ChatGPT (core)

- **Restore undo: done 2026-12-15 by Claude.** It used to have no undo: `ProgressStore.restoreBackup` replaces the current file outright. Keep the current profile as a retained copy (like the damaged-file recovery copies) before replacing, so a wrong restore can be undone from You › Recovery copies.
- **Step photos** live in the app target (`AppModel.savePhoto`/`photo`), as `photos/<path>-<step id>.jpg` beside the progress file. Nothing in the core changed. If backups should carry them, that's a format decision for the core.
- **Daily time** now lasts (`recommendation`: `.gentle` preference suggests gentle every step), with the test `dailyTimeIsALastingDefault`.
- **The network lint rule** now also scans `Sources/`.

## State at end of 2026-12-15

Built today:
- Daily time setting (lasting default)
- branded recovery screen
- calmer trail chips, and tips that wait for the next visit
- largest-text pass on all tabs
- debug `-seed` / `-tab` / `-freeTier` launch arguments
- `BoldShift.storekit` (purchases tested locally)
- Pro confirmation and the Pro row in You
- last-backup date
- network lint rule
- Pip's words fade in (TextRenderer)
- self-drawing path
- month browsing in Growth
- Low Power Mode pause for Pip
- 11-screen accessibility audit (`BoldShiftUITests`)
- Growth observation line
- "Rehearse it with Pip first", with the practised line carried into the step
- kind "Not today"
- honest reminder copy and an optional routine cue
- readable wide toasts
- journal text export
- `Scripts/check.sh`, `content_lint.py`, `screenshots.sh`

Also built 2026-12-15, later:
- Start and finish flows (`StepFlow.swift`), full screen, three pages each. Start: ready → slide to start → off you go. Finish: rating → keep a memory (photo from the library or camera, and a note) → success with confetti and the sparks count ticking.
- Photos are JPEGs (≤1600 px, file protection on) in `photos/` beside the progress file, named `<path>-<step id>.jpg`. Erase deletes them. **They are not in the JSON backup**; that needs a core decision (a zip, or base64 in the file).
- The camera needs `NSCameraUsageDescription` (set in both app configs).
- The success screen matches the moment: every 7th step is a camp (big burst, camp name, and "Back on Step N, you wrote…" from their first note); "Too hard" gets a warm glow and no confetti; the gentle version gets a small burst and "counts in full". Climb's own camp fireworks and success haptic stay quiet while the flow is open.
- Photos: Polaroid prints in the journal and a "Where you were brave" row in Growth; decoded photos are cached. Finish waits while a picked photo loads, and a photo that can't load (iCloud) says so.
- Sounds (`DesignSystem/Sounds.swift`): four tones synthesised in code (choose, commit, spark, camp), ambient session (silent switch, mixes with music), You › Sounds toggle. Debug seed `campEve`.

Next, in order:
1. Curriculum review: 8 `content_lint.py` findings left (7 long titles, one kept "weakness"), then `--strict`.
2. ~~Restore undo~~ done: the replaced progress is kept as a recovery copy (test `restoreKeepsTheReplacedProgressAsARecoveryCopy`).
3. Widget / Live Activity target (App Group snapshot, read-only widget, "today's step" activity; see Dynamic Island use cases above).
4. Manual VoiceOver pass and on-device checks (dictation, Face ID, notifications, StoreKit sandbox).
5. Decisions waiting on you:
   - 3 AM day rollover
   - include progress in device backups (done 2026-12-29, the owner's decision)
   - photos in JSON backups (a zip, or base64 in the file; today they are left out)
   - flip-over camp medallions (date reached and that day's note on the back)
   - a "steady yourself" breath before a step
   - onboarding micro-rehearsal
   - golden Pip icon at the summit

Every verdict on suggested projects: `docs/OPEN_SOURCE_REVIEW.md`. What to refine next (flow, hierarchy, copy, details): `docs/PRODUCT_NOTES.md`.
