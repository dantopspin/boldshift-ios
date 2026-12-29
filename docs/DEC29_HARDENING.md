# December 29 hardening release-candidate checklist

Base: integration/dec28-revival at 1bb4a5a61183713dc82f12d0d23ac0150ea2fbf3. No production release, price change or forced merge.

## Changes and checks
- V4 manifest migration; preserve V1/V2/V3 reading, legacy photo boundaries and retained copy restore. Before upgrading a real tester, export a backup. Do not downgrade a migrated primary to an older build.
- Draft-safe routing, keyed Live Activity finish, first-version guess reset, truthful recommendations, removable camp flags, summit paywall copy.
- Editorial pass: 360 unique IDs, descriptions, titles, tips, gentle/private instructions; same IDs, XP, slots and difficulty. Qualified human review remains required.
- Notification staging/renewal and stale snooze guards. Device scheduling, permissions, DST/travel and process termination remain verification items.
- Local thumbnail decoder, lazy journal groups, stale-result guards. Quantify actual performance rather than assigning a theoretical speedup.
- Full Swift and UI suite run by the integration workflow, with xcresult attachments. Linux source/static checks cannot substitute for those tests.

## Remaining macOS/device gates
1. Run the entire UI suite on a clean simulator, inspect screenshots at default, AX3/AX5 and Reduce Motion. Test iOS 18 and current iOS separately.
2. On real iPhone: Face ID, privacy lock, dictation, photos/EXIF and memory, cold-start route, drafts during interruptions, WidgetKit and ActivityKit at midnight/path switch, notification permission denied/revoked plus partial schedule/interruption, stale snooze and travel. Verify valid V1/V2/V3 migration, malformed/future version fail-closed, large-photo backup/restore and storage exhaustion. V4 writes deliberately cannot be opened by V3-only builds.
3. Measure cold start (XCTApplicationLaunchMetric), scrolling (Core Animation), memory (Allocations), idle/background energy (Energy Log) on a small and a large history, report baseline versus candidate. Do not label estimates as measured.
4. Sandbox purchase/restore/refund/expiry, pending or cancelled payment, and StoreKit production product setup. App Store Connect policy/support URLs, agreements, tax/banking, age rating, production signing, screenshots, archive and TestFlight upload remain owner/device gates per APP_STORE.md.
