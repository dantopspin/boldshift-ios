# Consolidated backend hardening — 2026-12-15

Base: Claude's consolidated main/design SHA 8da2b344525b30b1134c914f869a698e4343cb42. This branch is isolated from main and design. Existing midnight home-timezone day boundary and excluded OS backup policy retained per owner approval.

## Backup and finish
Version 2 JSON contains the same validated profile and an array of bounded JPEGs bound to path, challenge ID and completion day. A single protected atomic file makes progress, photo, note and rating commit together. Version 1 remains readable; restoring v1 intentionally restores no photos, and a full v2 undo copy of the current snapshot is retained before replacement. No old sidecar is read after v2 exists. Fresh install and damaged-primary recovery use v2. Failed validation does not change progress. Unknown versions remain rejected.

For existing v1 primary only, migration reads bounded regular, non-symlink legacy JPEGs for completed paths/IDs; clearly older photos are not reattached to later completions. Unmatched or older sidecars remain in the legacy directory, not displayed or exported, and are removed on explicit erase. Original sidecars are preserved after migration as a fallback rather than auto-deleted. Association of pre-existing photos cannot be proven beyond file identity and modification day. A malformed/oversized matching legacy image causes recoverable migration failure, not silent loss. Before shipping, test migration from real Claude builds and provide an explicit export/recovery path for unmatched sidecars. No promise of recovering photos already absent from a legacy backup.

Limits: 2 MiB per JPEG, 32 MiB total raw image data, 8 MiB profile, 64 MiB encoded file; image metadata/type and bounded dimensions on Apple platforms. New JPEG conversion is scale 1, <=1600 pixels, and uses reduced quality if necessary. These are engineering defaults, not owner-specified quotas. A full snapshot is rewritten for each change; profile/photo serialization latency and memory must be measured with a near-cap library before release. If too costly, use immutable blob generations referenced by an atomic manifest; never revert to independently overwritten sidecars. No encrypted export claim. Erase removes legacy directory before primary and reports failure; existing exported files and Apple purchases remain unaffected.

Finish flow uses the single actor transaction. Duplicate finish rejects; invalid note or photo never awards XP. Optional photo in journal has an explicit separate save, requiring exact completion day. Replaced snapshot including photos is retained for undo. No actual Xcode run in this environment. Tests added but not yet executed. No manual CI reruns.

## Curriculum
Seven long titles shortened, one pressure-language finding removed, 43 redundant timing suffixes stripped, IDs/day/XP/variants preserved. Strict content lint requires gentle and alternative. check.sh no longer hides swift test failure behind tail. Manual editorial review still required.

## Remaining approved work
- P0: test real v1→v2 migration, restore/undo/erasure, failed writes, large photo library performance, privacy snapshots, native compilation. Review photo import/cancellation/metadata handling on device.
- P1: integrate optional onboarding micro-rehearsal and comfort check-in; speaking only with verified on-device speech or private alternative; remove redundant Ready screen and improve success/camp/journal/calendar hierarchy with Claude's UI contracts.
- P1: read-only generic widget/opt-in Live Activities, deep link through normal authentication. Do not add cross-process writer, lock-screen personal details by default, or unverified app group/signing settings. Widget/Live Activity target, provisioning and real-device lifecycle remain separate.
- P2: local monthly recap, camp medallions, optional breath cue, summit icon eligibility and approved artwork. Dark palette and complete device/VoiceOver/StoreKit checks prior to release.
