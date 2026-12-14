# Design-system audit — 2026-12-14

Source review, not interactive QA. Existing native typography, Palette, Metrics, Motion and haptic tokens retained. Previous stable-size camera and Practice/Growth refactor preserve accessible native controls. Main remaining risks:

- Fixed visual camera has two Canvas layers; profile actual frame pacing on small and large iPhones, including rapid mode switches. Avoid claiming 120 fps without measurement. A changing caption may still alter vertical layout at accessibility sizes.
- Journey summit branch previously concealed step 60's optional rating: restore the same completion card on the final completion day, with summit-specific copy.
- Reflection dismissal confirmation guards normal dismissal only; app background lock may still discard a view-local draft. Verify actual modal privacy before release.
- Rehearsal and onboarding pinned controls must be checked at AX5 with keyboard and system sheets. Calendar list fallback remains in place.
- Font registration and variable axes need real device verification. App icon is a provisional full-bleed 1024×1024 RGB PNG, based on the shared Pip palette and mountain motif, not a final reviewed brand asset. OS masks corners; no pre-rounded alpha.
- Widget target deferred pending signing/privacy boundary; see widget-design.md.
- All 180 primary exercises now contain standard, gentle and private alternative text; the existing bundled-curriculum test now requires coverage across all 60 steps per path. Remaining legacy bonus, quotes and challengeWhys are not approved for exposure; professional editorial review still required.
