# BoldShift build plan

Start here in a new session. Read this file, then `DESIGN.md`, then build. Nothing below needs to be decided again unless the user says so.

## Decisions (approved 2026-12-13)

| Topic | Decision |
|---|---|
| App | Native SwiftUI rewrite of BoldShift (old Expo app: github.com/dantopspin/rork-boldshift; original web version: github.com/dantopspin/boldshift) |
| Platform | iOS 18+, iPhone, portrait. Liquid Glass on iOS 26+ with material fallback. Light theme first; dark is a token change later. |
| Account | Same Apple developer team as Money App: `4FUGKH9SC7`. Bundle ID `com.dantopspin.boldshift` (widget: `.widget`, tests: `.tests`). |
| Name | BoldShift. Full rebrand, same name. |
| Design | `DESIGN.md` (rules) + canvas https://claude.ai/artifact/3CLeoLckmMVWq7o1qnsLVW, page "Trail + mascot", rows Q1–Q6 and Q7–Q11. Direction: first-person "Toward the Summit" trail + Map view toggle, Pip the spark mascot. |
| Pricing | StoreKit 2, no RevenueCat. Weekly $3.99 with a 3-day free trial (introductory offer). Lifetime $29.99 (non-consumable). No monthly. |
| Free tier | Day 1 of any path is free. Paywall after Day 1 is completed (Q4). |
| Data | Local only: no accounts, no server. Privacy label "Data Not Collected". |
| Commits | Always `git -c user.email=252707634+dantopspin@users.noreply.github.com commit …`. Ask before creating the GitHub repo or pushing. |

## Content

`Content/content.json` is exported from the Expo app (plus `challengeWhys` from the original web app):

- `challenges`: 60 per path for `introvert` (Social Confidence), `speaking`, `assertiveness`. Fields: id, day, title, description, difficulty, baseXP, category, proTip, path.
- `challengeWhys`: one "why" line per day, days 1–60. Written for the Social path; Speaking and Assertiveness need their own (content task).
- `bonusChallenges` (60), `quotes` (57), `weekThemes` (9) + `pathWeekNames`, `xpLevels` (20), `achievements` (13).
- Lost in export, re-implement in Swift: achievement conditions (`progressMetric` + `target`; `consistency_king` = 25 days done **and** longest streak ≥ 20), and the per-path bonus flavour suffixes (in the old `data/bonusChallenges.ts`, `PATH_FLAVOURS`).
- New content still needed: a gentle version for each of the 180 challenges, rehearsal scenes, onboarding questions (Q9), Pip's lines, notification copy.

## Old-app bugs to not carry over

- The reflection photo was never saved.
- "Today" was computed in UTC, so streaks broke for users far from UTC near midnight. Use the user's calendar day.
- A checksum mismatch wiped all progress. Never delete user data on a read error.
- `expo-location` was installed but unused. Ask for no permissions we don't use.

## Build order

Each phase ends with a build in the simulator and `design_lint.py` at 0 problems.

Reviewed Kavsoft components to adapt are in `Reference/Kavsoft/` (see its README for which phase uses which, and the adaptation rules). Keep `Reference/` out of the app target and out of the lint's source list.

1. **Project + design system.** Xcode project (app, widget extension, tests; synchronized folders like Money App). `DesignSystem/`: `Palette`, `PathTheme`, `Typography` (bundle Bricolage Grotesque + Nunito Sans, OFL), `Metrics`, `Motion`, `Haptics`. Port `Scripts/design_lint.py` from Money App and adapt its rules to `DESIGN.md`. Contrast unit tests for section 3.
2. **Model + store.** `Path`, `Challenge`, `Progress` (Codable, saved to a file or SwiftData), streak logic with local calendar days, monthly freezes, XP, achievements, gentle-version completion. Unit tests for streaks around midnight and time zones.
3. **Journey: Trail view (Q1).** The scene in SwiftUI `Canvas`/shapes, Pip placeholder (SVG-equivalent shapes), today bar, scene chips, the five stop states, scrolling the camera along 60 days.
4. **Completion + states (Q2, Q3, Q7).** Celebration sequence, mood + voice note, dusk "at risk" state, freezes, camp poster + share sheet.
5. **Map view (Q6)** and the Trail ↔ Map camera transition. Fix the lighting so lit faces point at the sun (top right).
6. **Onboarding (Q9, Q10)** and notification permission + reminders (including the trial-ending reminder).
7. **Paywall (Q4)** with StoreKit 2 and a `Products.storekit` file for the simulator.
8. **Journal, Badges, You** tabs (not mocked yet: design them from `DESIGN.md` components, show the user before building).
9. **Widgets + Live Activity (Q8).**
10. **Rehearse with Pip (Q11).** On-device speech (`SpeechAnalyzer` on iOS 26, `SFSpeechRecognizer` fallback); the feedback approach needs its own design decision.
11. **App Store prep:** icon, screenshots from the Trail view, privacy label, review notes, localisation plan. Ask for a rating with Apple's `requestReview` only, right after the first camp poster and at most once per version; no custom pre-prompt.

Friend sparks on the Map (v1.1) and final Pip art in Rive (needs a character designer) come after v1.

## Open questions for the user

- The Journal, Badges and You tabs have no mockups yet.
- Who writes the new content (gentle versions, rehearsal scenes, Speaking/Assertiveness "whys")? It could be drafted by Claude and edited by the user.
- Rehearse with Pip: fully on-device rules-based notes, or an on-device language model where available?
