# Activation and practice recommendations

- Replaced passive onboarding acknowledgment with a skippable one-response practice after situation selection. Explicit situation wins over path default. Answers remain in memory and no journey progress is awarded.
- Practice uses the existing core recommendation policy; a recent explicit hard rating (even if a newer completion is unrated), gentle preference or return after a missed day suggests a private guided part. The full library remains accessible. No confidence score, mandatory difficulty change or new data collection.
- Existing profile persistence and entitlement boundaries unchanged. No upstream source or runtime dependencies copied. The previous onboarding state-machine prototype remains for existing core tests; live onboarding keeps its existing SetupStep owner and uses RehearsalSession for practice.
- Core and UI regression tests added; visual, accessibility, device and localization review still required. First-session timing has not been measured.

- Rehearsal buttons capture the rendered session token, rather than fetching the latest token on invocation. Invalid script loading now has a dismissible error state. Onboarding back/skip ignore stale rendered steps.


## Experience follow-up (2026-12-29)

- Revisit hard-rated earned steps only, with a two-day breathing space, at most two suggestions, deterministic rotation by saved civil day and preference-aware ordering. Hide or postpone for seven days; all hard-rated steps remain accessible via Other difficult steps and reset is available. Preferences are protected local display data, not an archive or new completion.
- Recommendation respects the selected path, explicit situation and exercise identity. A private-version completion is not evidence that a real-world task felt easy, so it never leads to the full step; two private steps in a row that went fine suggest the gentle one. A deferred attempt does not infer difficulty. Gentle/standard/private choices remain available. No confidence score, FSRS package, analytics or engagement tracking.
- Signature native Core Haptics for earned daily spark/camp/summit, ordinary selection feedback for a chosen rehearsal response. Respect mute, scene lifecycle, Reduce Motion, and low power; no sound asset change.
- Four generic daily reminder messages rotate by local civil day, retaining chosen time, quiet-day and snooze policies. The optional routine cue is user-provided; no behavioural tracking.
