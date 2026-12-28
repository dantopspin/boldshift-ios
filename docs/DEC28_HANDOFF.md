# December revival integration handoff

Branch: integration/dec28-revival, based on main at 25cac917a31ac0e29d682ee8fa708f318055b138. Keep main unchanged until the integration gates pass. No third-party runtime dependencies or custom backend added.

## Implemented
- 360 original exercises: 60 original + 60 alternate candidates per path. Existing canonical IDs, base awards and level/category preserved; resolved order uses stable profile seed and recorded IDs. Old in-progress/deferred selections stay stable. Unused exercises are available as private, no-award practice after summit, not a destructive reset.
- JSON v2 supports photos: completion + rating + note + photo reference are a single authoritative transaction. New images are bounded to 192 KiB, staged atomically, and backed up by immutable UUID. Restore retains previous complete archive. V1 imports accepted; older app versions fail closed on v2. Legacy primary migration preserves source files. Bad legacy photos are retained but not attached, with a warning; oversized legacy archives can fail explicitly. Explicit erase includes photos and recovery copies; unreferenced blobs can remain locally until erase.
- Dictation start/authorization/stop token, on-device requirement, background and dismissal cancellation, timer handoff, stale callbacks rejected.
- Climb uses one cover enum; both completion entry routes use finish flow. Start removes redundant Ready screen; rating Continue and Skip separated; rendering expressions split for older Swift compiler. Siri/Shortcut and URL route to Climb without bypassing lock.
- Native widget target: generic read-only Today shortcut and ActivityKit plus Dynamic Island; explicit opt-in title cue with no notes or personal data, disabled when biometric lock is on, ends on app reconciliation at completion/defer/restore/path changes; stale at local midnight when app is suspended. No App Group, no extension writer, no background push. Widget/Activity requires real-device and signing tests.
- Strict content lint gate added to CI; integration branches trigger CI.

## Verification boundary
Earlier CI iterations passed 76 then 78 Swift tests. The earlier iOS builds exposed Xcode 16.4 type-check failures in legacy reminder and animation expressions; source changes address these. Inspect the latest CI run for final authoritative results. Latest local Python design lint, lint tests, contrast, strict content lint and git diff whitespace checks pass. No iOS simulator or Swift toolchain on the working machine. CI builds are not device tests.

## Remaining release gates
- Independent review of all 360 exercises and supplemental copy; not validated clinical content.
- Actual simulator flows, accessibility (AX3/AX5/VoiceOver/Reduce Motion), small screen layouts. Device microphone permissions and interruptions, Face ID, notifications, StoreKit sandbox and photo picker.
- Verify WidgetKit embedding, automatic signing and the Lock Screen/Dynamic Island on an eligible physical device. Stale activity is not guaranteed to be removed at midnight while the app is suspended. No widget progress snapshot or App Group yet; intentionally no extension writes.
- Dark mode, broader visual polish, localization, deeper personalized scheduling/weekly recap and future full replay journeys remain separate product work. Keep design/final-screens handoff; do not remove the live onboarding/other state models without adapting coverage. Existing tested onboarding prototype remains separate from UI.
- Confirm legacy migration with actual old JPEGs and low-disk conditions. Exported backups are not encrypted. Recovery copies/orphan blobs intentionally persist until explicit erase (do not promise selective physical deletion of all old copies).
