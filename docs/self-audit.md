# Implementation self-audit — 2026-12-14

Baseline 6156f2d: both automatic CI jobs passed. This was a source-level review of domain, persistence, purchase, reminder, privacy, onboarding, Climb, Practice, Growth, export, design system and build configuration. No interactive simulator or device was available. Owner prefers batching, not waiting on individual CI runs.

## Fixed in this batch
- P1: first-launch backup import missing; add explicit preview/confirmation and non-overwriting install.
- P1: paid operations could overlap during StoreKit entitlement lookup; busy gate now acquired before await, canonical challenge verified and cancellation checked.
- P1: profile mutation allowed replacement of a completed path; require same identity and immutable completion prefix at both path mutation and store transaction boundaries. Reject altered pending award/unsupported pending variant against curriculum.
- P1: unbounded reads before validation; bound reads and export at 8 MiB. Oversized corrupt primary stays untouched.
- P1: local-only promise did not exclude automatic device backups; exclude app-owned directory, explain manual export. Verify platform behavior. **Reversed 2026-12-29 by the owner:** progress is included, so a new phone doesn't mean starting over.
- P2: stale reminder refresh could overwrite newer scheduling UI; serialize refresh and display denied authorization.
- P2: cached purchase products and startup lock state; clear stale products, refresh on active, check active entitlement before purchasing, show checking state.
- P2: paid attempt could not be deferred after expiry; expose stop action.
- P2: cancelled successful authentication did not show retry message; align reported result.
- P2: file timestamp required-reason API disclosure added; verify manifest at release.
- P2: date bounds at domain clock and completion.

## Remaining release blockers / explicit trade-offs
- StoreKit product IDs proposed only. No sandbox test configuration yet. Verify subscription grace period, billing retry, refund and revoked access, pending approval, transaction finish/delivery, offline entitlement and Apple account switching. Grace-period access currently conservatively follows nominal expiration and needs a real StoreKit policy decision. No live products or published privacy policy.
- Privacy overlay cannot be assumed to cover every modal/app-switcher snapshot. Real-device checks mandatory; background lock can discard unsaved drafts. App lock is not encryption independent of device protection.
- Backup restore intentionally replaces history after confirmation; export first, no automatic previous-profile copy. Corrupt originals retained only on recovery; >8 MiB requires manual support rather than unbounded read. No complete erase-data flow yet. Export is plaintext. No cloud sync.
- Incomplete curriculum: 63/180 revised; 117 draft plus bonuses/whys/quotes/tips require review and specific alternatives. Do not release paid catalog as complete until content gate is satisfied. No clinical validation claimed.
- Onboarding rapid-tap/AX focus, small screen safe areas, large text, calendar grid, privacy modal lifecycle, native poster sharing, custom font registration/weights/coverage and motion performance need interactive verification. Camera and Pip are prototypes, not final visual polish.
- Current check-in view uses date on render rather than an independent midnight timer. Practice scripts are intentionally local/ephemeral. No widgets, app icon, production signing or TestFlight verification yet.
- Architecture remains single app-process writer. No extensions should write the primary. AppModel still initializes/reads store on main actor; profile size bounded, profile I/O performance needs profiling. No automatic clock tamper prevention for offline practice history; no purchase entitlement in exported progress.
- Final CI/release gate unchanged; latest batch unverified until automated run completes. No claim of exhaustive bug freedom.

## CI follow-up
Automatic CI on 39f9a0a exposed a regression from the bounded reader: FileHandle returned Cocoa code 4 instead of 260 for missing files, causing 12 first-creation-dependent tests to fail. Normalize only missing-file open errors, preserving permission/corruption failures; add a direct regression test. Native build also rejected passing a reused notification-center object to async authorization/add methods. Use completion callbacks and transfer only the result through continuations, retaining strict concurrency. These fixes are submitted together; do not treat them as verified until the new automatic checks pass.

## P0 follow-up
Explicit local-data erase from Settings and recovery screen, with destructive confirmation, exact-file scope, recovery copies deleted before primary, old store invalidated, app lock/preferences/reminders cleared after success. Exported files and purchases are untouched. Partial recovery-copy deletion on filesystem error is disclosed. StoreKit verified grace status and renewal info now support a signed grace expiration; revocation/upgrade still fail closed. Duplicate purchase check uses a fresh lookup, and subscription management remains available after expiry. Real StoreKit sandbox and modal privacy checks remain required.

## Later editorial and design pass
All 180 primary exercises have a development editorial review and variant coverage; previous 117-primary-task blocker resolved at source level. Supplemental legacy bonus/quote/why copy and independent qualified review remain pending. See docs/design-audit.md and docs/widget-design.md. Step 60 rating restored on completion day; provisional app icon integrated. No device verification claimed.
