# BoldShift build plan — revised 2026-12-14

Owner approved the product audit. This plan supersedes earlier conflicting decisions. DESIGN.md remains the visual reference; its interaction rules must be reconciled with this plan before building UI.

## Product decisions
- Native SwiftUI, iOS 18+, iPhone portrait. Native system glass on iOS 26+, materials earlier. Preserve existing mountain, Pip, type, palette, and motion tokens.
- Confidence is a skill. Train it. Practical communication skills, not therapy or diagnosis.
- Three independent saved paths, 60 completed stops at a flexible pace. Eight camps plus summit. Never erase progress when switching paths or missing days.
- Climb / Practice / Growth / You. Practice: scripted rehearsal, situational preparation and custom challenges. Growth: journal, optional self-reported skill assessments, badges and camp posters. No clinical scores.
- Pip grows with accumulated completion; recent activity affects glow, not size. One subtle idle animation; save before celebrations.
- Three onboarding questions (goal, situation, daily time), optional private rehearsal, and immediate reveal with the actual first exercise and explicit version selection. Start now saves the setup and first attempt in one initial write; Start later saves just the plan. No simulated processing or reward before completion.
- Initial free tier seven stops per path, on two paths; the third path comes with Pro (owner, December 2026). Test three versus seven after release. Prices chosen by the owner (December 2026): monthly $14.99, lifetime $79.99, and a welcome price of $49.99 for lifetime, shown after the plans are closed on three days at most; lifetime starts at a launch price of $59.99, shown with its saving from day one, and goes to $79.99 later; no weekly, yearly or trial initially (a yearly plan at $59.99 would cost more than owning the app at the welcome price). Verify actual StoreKit terms. Journal, earned progress, export and reset always accessible.
- Local only, no accounts/cloud/third-party analytics. Private notifications, optional Face ID, verified backup/restore. Speech only if on-device processing explicitly required and supported; typed/scripted alternative. Future friends require separate opt-in architecture.
- Public repository retained at owner's direction, including reference samples; verify applicable redistribution terms with the author. References excluded from app targets.
- Swift 6 strict concurrency, zero dependencies, pure domain logic, explicit state, versioned atomic persistence, migration and regression tests. Widgets read-only until coordinated cross-process writes are implemented.
- First implementation uses Gregorian local days in user's stored home timezone; disclose boundary in settings; automatic zone switching deferred. One completed journey stop per path/day. No double XP or backdating. Comeback recommendation after breaks.
- Adaptive difficulty starts with variant recommendations based on explicit preference and recent ratings; never force escalation after a single rating. Later context-aware challenge selection must preserve stable historical IDs. Mood separate from difficulty.
- Preserve existing developer team 4FUGKH9SC7 and bundle ID com.dantopspin.boldshift (widget .widget, tests .tests).

## Content release gate
Legacy content is draft, not a validated curriculum. Audit all 180 tasks, 60 bonuses, quotes and tips for safety, realistic context/duration, consent, cultural differences and accessibility. Add specific gentle and safe alternative versions and per-path whys. No consequential required actions, no medical or guaranteed outcome claims. A user can defer safely without losing progress. Seek qualified review before release. Fix halfway threshold to 30; achievement targets exist in JSON (compound consistency: 25 completions AND longest streak >=20).

## Build sequence
0. Align specifications and content; explicitly identify release blockers.
1. Swift 6 domain package, deterministic progression, persistence, tests, CI. Then native Xcode app target, design tokens, font licenses, lint and contrast tests.
2. Vertical slice: onboarding -> today -> challenge variant -> persist completion -> optional difficulty rating -> next day. Independent paths, comeback, Trail. Test before decorating.
3. Practice with scripted rehearsal and custom challenges; Growth and journal; optional weekly self-assessment, private backup/restore, biometrics.
4. Map camera, Pip, camp posters, StoreKit 2, reminder deduplication, read-only widgets. Prefer native sheets and tab bar.
5. TestFlight: content sign-off, AX1–AX5, VoiceOver, Reduce Motion, small devices, iOS 18 fallback, real StoreKit lifecycle, persistence and recovery. Review local privacy and accessibility.
Later: Rive, optional on-device speech/model, Live Activities and collaborative friends. No artificial urgency, leaderboard or forced review.

## Regression guardrails
Old app lost reflection photos, used UTC calendar days, wiped data on checksum mismatch, installed unused location permissions. Never repeat these. Persist before celebrating, fail closed on corrupt or unsupported storage, don't duplicate completion/XP. Never gate personal data behind purchase. Use owner Git identity when committing locally; ask before push unless explicitly authorized for current work.

## December revival decisions
- Keep 60 slots per path and eight camps. A second independently authored exercise per slot gives 360 total, 1,080 standard/gentle/private versions. Persist a per-profile selection seed, retain started/deferred assignments, and resolve historical identity by recorded ID. Difficulty adaptation stays with explicit gentle/standard/private variants and does not change the slot's level. A summit unlocks unused exercises as private practices with no second award or reset.
- V2 JSON export carries memory photos with immutable UUID references. Profile persistence writes the small manifest only; attachments stage before the commit. V1 imports remain supported; a legacy primary migrates known earned photos without attaching stale files to unrelated completions. A portable backup requires all photos to pass bounded JPEG decoding. If the current archive cannot be made at restore time, retain a labelled local manifest and the immutable attachments; local recovery can restore history with explicit disclosure of unavailable photos. Conflicting imports get new attachment IDs, never overwrite local files. Large legacy exports can fail explicitly; the source is retained.
- Widget defaults to a generic native shortcut. Optional Home Screen progress uses a minimal read-only App Group snapshot; configure and sign both App IDs before release. Lock Screen widgets remain generic. Opt-in Live Activity is a read-only Lock Screen cue; it becomes stale at the saved timezone's midnight, and the app ends it on next reconciliation. No cross-process writer, server, or "done" mutation.

## Onboarding and runtime verification follow-up
- First exercise preview uses the saved seed; setup validates the exact preview against the curriculum before initial persistence. Variant override applies to that attempt only. The three seeded simulator smoke cases cover start later, preview/variant handoff and corruption recovery; broader accessibility, hardware and StoreKit remain release checks.
- Growth uses the existing completion records to replace the duplicated all-time day metric with a rolling seven-day step count. Its journal preview and calendar match the selected path; camp ticks match the actual seven-stop boundaries and zero progress is empty. Saved civil days are formatted in the home timezone. No additional data or psychological scoring.

## Purchase and runtime validation follow-up
- Serialize entitlement refresh publication, verify transaction product/type, and acknowledge positive transactions only after matching access is present. Subscription grace needs a verified matching current transaction and renewal status. Never acknowledge an unverified or unknown purchase.
- Maintain the existing StoreKit products, local catalog and native subscription management; prices as chosen by the owner above, with the welcome price as its own non-consumable product. App Store Connect is set up by the owner. Keep personal data available when access expires.
- Exercise local StoreKit purchase, restore, refund and expiration with a test-only catalog in serial simulator tests. Verify completion retained on actual app relaunch using an isolated Debug seed, and add a large-text onboarding reachability check. Production sandbox and physical-device QA remain mandatory.

## Growth recap follow-up
- Derive seven-day version and optional rating counts from earned history in the selected path. Recompute on rating edits, path changes, clock changes and relaunch; no storage migration, new scoring, notifications or paid gates. Test boundaries, future exclusion, unrated steps and path independence.
- Reflow Growth calendar at accessibility sizes and run actual simulator audit/reachability checks with screenshots. Continue to require physical-device VoiceOver and Reduce Motion verification.

## Climb large-text layout
- Reflow Climb at AX sizes using existing step presentation and durable start/finish actions. Keep normal trail and slide interaction unchanged. Use a native button for the AX start ritual, expose the existing all-steps list, and test a full AX5 completion. No change to entitlement gates, persistence or curriculum.

## Interaction craft follow-up
- Consolidate the existing button feedback, apply identical short cross-fades to internal step pages in both directions, use cancellation-safe real-position slide tracking, and improve transient toast gestures. No new runtime dependency or change to the step's actual commitment, cancellation, completion or billing boundaries.
- Native sheet geometry replaces the pre-iOS 26 inset/shadow workaround. Scroll compact overflow and use a large accessible tray. Pause idle Pip outside the active uncovered journey/welcome; preserve the brand artwork and earned celebration behavior.
- Add actual palette contrast checks for pressed Reduce Motion state, short-drag-then-commit regression, and default/AX5 support tray interaction screenshots. Physical-device motion, old-runtime sheet geometry, VoiceOver, Reduce Motion, and visual inspection remain release gates.

## December 29 hardening
- V3 envelope protects new private records from pre-hardening readers that silently omit unknown fields. V1/V2 imports and V2 retained local manifests still read; a valid older primary is upgraded atomically. Once upgraded, do not downgrade to V2-only builds. Starting an attempt assigns a fresh optional activity identity; re-entry cannot overwrite the guess, and only a keyed current attempt can open a finish page.
- Keep presentation-bound drafts and purchases intact during incoming navigation. Expired requests do not displace celebrations. An unkeyed legacy finish link opens the ordinary step picker, never a finish flow.
- Reminders stage a full replacement in the inactive bank before removing the previous bank; failed/cancelled adds clean up the staged bank. Completion silences the saved home day even when the reminder clock is local. A token prevents obsolete notification snoozes, and snoozes are offered only once. Apple does not provide an atomic multi-request operation: a process kill during staging can leave orphaned pending requests until reconciliation; test interrupted updates on a device before release.
- Recommendations keep difficulty and nerves distinct, honour two-minute preferences, and match rehearsal context using stable exercise IDs and relevant situation preferences. A repeated start is idempotent until stopped. Photo previews decode off main at a bounded pixel size, cache only current immutable identities, and reserve layout during loading. Existing photo files are unchanged.
- Full UI suite, Swift core tests and unsigned Release check run on the macOS integration gate. Do not merge until those checks and device verification are green.

## V4 reliability follow-up
- Accept V1–V3 input and write V4 manifests/portable backups. Do not downgrade to a V3-only reader. Recovery writes a protected digest fence before the primary save; a secondary copy is automatically usable only when it matches a pending fence. A valid primary repairs the copy, and an interrupted save with no trustworthy primary goes to explicit recovery rather than onboarding.
- Current event slot identity must match the plan, while historical segments before a rescheduled plan and begun steps on a closed plan remain valid. Nerves are optional in first-win onboarding. Retain the post-event controls while unfinished preparation remains; auto-prompt only within the first week.

## December 30 follow-up
- Keep V5 encoding and resolve a remembered swap or pick against the original V5 ordering. The current ranker considers new skills, the chosen situation, practice count and recency, only within the next slot. The seeded first step, event overrides, assigned steps and completed IDs remain unchanged. Daily time and difficulty stay in the existing variant engine; no rank penalty for a missed day or an unfinished attempt.
- Classify the authored context of each version independently of its difficulty: interaction, private practice, preparation, or general (uncertain/flexible). All event steps are preparation for an event, even if someone helps rehearse. Growth counts the type of exercise, not proof of a real-world outcome. The original text, IDs and rewards remain unchanged.
- Add optional learning touchpoints on steps 8, 14 and 21 as well as the original first week. Draft content still requires editorial and safety review. Do not make lessons or revisits mandatory for earned progress.
- Validate repeat-plan IDs against their exact event catalog, date bounds, archived event references, chosen lines and saved planned versions. No new persisted fields. Keep existing V1–V5 migration.
- Suppress the welcome price on hard-rated days and planned repeat-event days; show it once the free camp is earned on any path and the summit is not yet reached, wherever the plans were opened (owner, 30 December 2026). One small sheet at most, once a day, three times in all. Contextual copy distinguishes flexible preparation from dated events and excludes private emotional ratings. Keep history and safety controls free. Require the reviewed screenshot baseline on its documented runtime; a missing runtime or unreviewed screenshot still needs Mac/device QA.

## Flexible preparation programs
- Reuse RepeatPlan and the five existing event catalogs to create seven- or fourteen-practice-day programs accessible before the summit. The schedule is flexible with one practice per home civil day, no expiration, no catch-up and no extra journey awards. A dated climb event can coexist; only one off-climb run can be pending. Preview all selected exercises before starting, private variant default, any supported version available. Existing verified Pro checks govern start/completion; stopping and program history remain readable and free.
- Write V6 envelopes for explicit program length and 14-step off-climb histories; continue to read V1–V5. No downgrade to V5-only builds, no deletion or reinterpretation of old histories. Validate record shape, catalog membership, immutable plan identity and append-only earned days on transactions.

## Preparation reliability and earned history

- Apply the existing busy/store transaction boundary before refreshing verified StoreKit grants for off-climb starts/completions and additional own challenges; check cancellation and grant expiry at the mutation boundary. Keep access decisions and rewards unchanged.
- Failed preparation completion stays on the selected exercise and version with a reset slide; a seeded Debug regression can reject the first save and prove one successful retry.
- Reuse the existing preparation history from Growth and Practice, deriving only the completed prefix from saved IDs and dates. Active and past preparation history stays free; no new persisted fields or archive migration, and neither preparation nor history awards climb progress.

## Rehearsal-to-application and weekly evidence

- A recommendation associated with a specific exercise offers an explicit hand-off through the existing Climb request router. Freeze the exercise identity, path and home civil day when the rehearsal starts; revalidate current access and the resolved exercise before opening its ordinary start/active page. Never auto-start or finish. The chosen authored opening line is an optional in-memory cue, scoped to that exercise/day or the original custom challenge; no record of choices, transcript, or new progress field.
- Enhance the selected path's rolling seven-day recap with paired, explicitly provided before/after nerves answers, and separate counts of logged brave moments and completed personal challenges. Ignore missing pairs, waiting challenges and outside-window records; neither counts nor comparisons are a diagnosis or confidence score. Earned history stays free and no new archive format is needed.

## Scenario personalization and optional revisit discovery

- Use the 30 specialized authored scenarios already bundled alongside six general scripts. Assign a primary and optional directly relevant skill to each; choose within the established situation for a matched exercise. Match only explicit authored event concerns where available. Correct independently authored paired-exercise situations (notably group contribution versus presentation and explicit calls); no exercise identity, wording, slot, difficulty, XP or history changes.
- When no climb exercise is ready and there is saved skill history, suggest a different skill in the chosen/authoritative situation using actual 30-day practice count, last practice date and home-day tie rotation. Missing history is not failure; first-use keeps the general script. Keep the existing gentle/private/returning pace decision separate from the specific scenario. No new record of rehearsals, no unsupported confidence score, no forced escalation. Explicit current preparation takes priority and its rehearsal never carries a climb target.
- Show at most one optional hard-rated revisit on Practice, from the existing read-only suggestion ranking and two-day breathing space. Defer it while a preparation plan, current attempt or imminent event is active. Reuse hide/postpone/reset and the one-week completion cooldown. Keep full archived access in More; the practice cover remains open through the done screen even after the display suggestion is suppressed.


## Post-summit continuity

- Keep the finished climb immutable. Promote the existing unused bank to an optional featured private practice on the completed selected path. Select deterministically for the saved home day, use the exact authored alternative and situation, and rotate through the bank without recording private rehearsal activity. The same searchable skill library stays available independently of the suggestion; a presented rehearsal keeps its selected script through day changes. A pending off-climb plan or upcoming event on the selected path takes precedence.
- Prioritize Keep practising from the summit and finished Climb card; preserve Celebrate, share and explicit other-path selection. Native accessibility reflow allows all summit actions at AX sizes. Existing free rehearsal and earned-history access applies even after Pro expires; no new progression, subscription gate, analytics, or persisted field.
