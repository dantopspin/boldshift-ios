# Handoff: design/final-screens (2026-12-14)

Branch `design/final-screens` (PR into `feat/product-foundation`). Claude builds UI here; ChatGPT owns the backend on `feat/product-foundation`. Commits carry `[skip ci]`. Mockups: the "BoldShift final screens" canvas artifact (boards 1–36).

Before finishing any change: `python3 Scripts/design_lint.py` (0 problems), `swift test` (67 pass), and an `xcodebuild` of the BoldShift scheme.

## Built and checked on the simulator

- Onboarding (welcome, path, Pip's reply, situation, time, reveal); Climb trail with sparks, camp chips, Pip bubble, road glide, three landscapes by camp.
- Step sheet, completion card with rating and note, tomorrow card, first spark, camp guide, coach marks.
- Practice, rehearsal engine UI (choose, feedback sheet, private practice, done, leave tray), Growth, journal with filters and "Try gently" revisits.
- You, paywall (plans only show with StoreKit products), reminders primer, privacy lock, hold-to-erase, support tray, toasts above sheets.
- Moments: Pip's six expressions (rehearsal follows the engine's expression), Camp 1 reached at the free limit, welcome back after a break, summit celebration.

Testing a state: seed `Library/Application Support/BoldShift/progress.json` in the app container (completions with `challengeID`, `dayOrdinal`, `variant`, `xp`). Attempts must use `variant: standard, xp: 50` or the store rejects the file.

## Built, not yet seen running

- Forest landscape (camps 4–6), the road glide on a new day, camp fireworks after step 7, the summit opening by itself after step 60, rehearsal faces past the first line.
- Largest text size (AX5) and Reduce Motion on the new moments.
- On a real phone only: dictation, Face ID lock, notifications, Siri shortcut, StoreKit sandbox purchase and restore.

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

**P0 · Error and recovery states.** "Unable to open progress" (shown when `progress.json` can't be read) is plain system text on white: no Pip, no brand type, no card. It's the most worrying moment in the app and looks like a crash. Restyle it with the brand: Pip resting, "Your progress is safe" first, then Try again (primary), Choose backup (secondary), Erase as a quiet destructive link behind the hold-to-confirm tray. Same pass for the paywall's "Plans are currently unavailable" state.

**P0 · Visual hierarchy and cognitive load on Climb.** On welcome back the trail showed four overlays at once: the camp chip, the Next chip, Pip's bubble and the sparks chip, plus the card. Rule to add: at most two overlays on the trail; Pip's bubble wins, then Next; the camp chip only when the next stop is a camp.

**P0 · Presentation consistency.** Tapping "Start gently" opened a coach mark ("A gentler version, any day") over the step the user had just chosen. Tips should never appear right after an action; show them on the next quiet visit. Check that the summit and first spark (full-screen covers), the paywall and the step sheet each enter the same way.

**P0 · Safe areas and keyboard.** At the largest text size the Climb title sits close to the status bar. The note editor with the keyboard and the dictation button up hasn't been checked on a small phone (iPhone SE size).

**P1 · Accessibility and Dynamic Type.** Climb, Camp 1 reached and welcome back are fixed at the largest size. Practice, Growth, You, the step sheet, rehearsal and the paywall still need the same check. VoiceOver order on the trail overlays hasn't been checked.

**P0 · Settings gap (found 2026-12-14).** After onboarding there is no way to change the path or the daily time: You has no setting for either, and only the summit screen offers another path. Onboarding promises "You can switch any time". Add Path and Daily time rows to You (the core `select(_:)` already exists). Then add one line on the reveal saying both can be changed in You.

**P1 · Localization and text overflow.** All copy goes through localized strings, but long eyebrows ("CAMP 1 REACHED · 7 STEPS OF COURAGE") already wrap in English; German and French will be about 30% longer. Check chips (Next, camp, sparks) with a pseudo-language.

**P1 · Redundant UI.** Fixed: the summit card now reads "All 8 camps · Step 60" under the "Summit reached" header.

**Fine as is:** choice load (welcome back offers one recommended action plus "See versions"), motion (every new transition has a Reduce Motion branch), component consistency (one button and card system).
