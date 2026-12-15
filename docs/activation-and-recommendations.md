# Activation and practice recommendations

- Replaced passive onboarding acknowledgment with a skippable one-response practice after situation selection. Explicit situation wins over path default. Answers remain in memory and no journey progress is awarded.
- Practice uses the existing core recommendation policy; a recent explicit hard rating (even if a newer completion is unrated), gentle preference or return after a missed day suggests a private guided part. The full library remains accessible. No confidence score, mandatory difficulty change or new data collection.
- Existing profile persistence and entitlement boundaries unchanged. No upstream source or runtime dependencies copied. The previous onboarding state-machine prototype remains for existing core tests; live onboarding keeps its existing SetupStep owner and uses RehearsalSession for practice.
- Core and UI regression tests added; visual, accessibility, device and localization review still required. First-session timing has not been measured.

- Rehearsal buttons capture the rendered session token, rather than fetching the latest token on invocation. Invalid script loading now has a dismissible error state. Onboarding back/skip ignore stale rendered steps.
