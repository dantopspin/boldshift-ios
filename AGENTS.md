# BoldShift engineering guardrails

Read BUILD_PLAN.md, DESIGN.md and this file first. These rules apply to all agents. Borrow patterns from Koppi, not its finance domain, brand, deployment target or protected monetization implementation.

## Architecture and state
- Swift 6 strict concurrency, iOS 18 minimum, native SwiftUI, no new runtime dependencies without owner approval.
- Use explicit enums for exclusive flow states (onboarding, challenge, sheet, recording, purchase, animation); at most one sheet per surface, driven by an optional Identifiable enum.
- One app-process ProgressStore writer; no UI mutation of authoritative progress before a durable transaction succeeds. Inject clock, content and entitlement at the action boundary. Never trust a button's visual locked state alone.
- Stable path and challenge identifiers; immutable completion and XP awards. Cancelled tasks must not update a dismissed screen. After an awaited sleep check cancellation; avoid detached UI tasks.
- No implicit data deletion, reset, destructive path switch, or treating corruption as first launch. Validate backup before explicit restore; preserve original on failure. Never put notes, voice transcripts or user data in logs or analytics.
- Reference/Kavsoft stays public at owner's direction, excluded from app target. No finance code, assets or product IDs copied from Koppi.

## Design and access
- Palette, Metrics, Typography, Motion and Haptics are the only sources of UI constants. Design exceptions require a reason and same-change design spec update. No raw springs, default withAnimation, one-off colors or fixed text sizes in feature views.
- One primary action; native navigation, tabs, sheets and safe areas. No bottom obstruction, accidental layout jumps, non-native fake glass, dead space or coming-soon placeholders. Use glass on controls only, not content. Use availability guards for newer APIs.
- Press feedback is scoped to the pressed surface (not surrounding layout); respect Reduce Motion, Dynamic Type AX1–AX5, VoiceOver, 44 pt touch targets, contrast and haptics preference. Stop loops while backgrounded or covered. Persist before celebrating; skip/cancel animations safely.
- No medical claims, shame, forced escalation, streak punishment, psychological scores, unsafe tasks or fake progress. Safe alternatives and deferral always available for released challenges.

## Release and security
- Keep purchase, restore, entitlement, persistence and deletion boundaries isolated; no cosmetic PR may alter them silently. Add regression coverage whenever changing these areas. No product price hardcoding in released UI. No paywall blocking access to personal history.
- Do not request notification, mic, photos, biometric or other permissions until a real user-initiated feature requires them. On-device speech must be explicitly enforced; no network fallback disguised as local.
- No credentials or real personal fixtures. No logging sensitive content. Keep third-party references and test fixtures out of the release bundle.
- During early prototyping, batch coherent changes and avoid redundant CI reruns or waiting on every intermediate commit (owner decision 2026-12-14). Preserve the existing automatic checks. Run swift test, python3 Scripts/design_lint.py and the simulator build at integration/release gates; final review/merge requires green CI, no new warnings, and disclosure of unverified checks. UI PRs require default, AX3/AX5, Reduce Motion screenshots and device checks before release. Do not claim simulator testing from CI build alone.
- Keep changes in small reviewable commits; no force push or merge with failed checks. Owner authorization required for production releases, destructive actions or repository visibility changes.

## Before adding a feature
Confirm the use case, check existing code, define the state transitions and failure paths, add tests, use the design system, and remove obsolete implementations in the same change. Do not build duplicate abstractions just because a reference exists.
