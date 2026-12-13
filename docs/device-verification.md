# Device verification gates

CI builds and SwiftPM tests do not establish interactive or device behavior. Before merging UI changes for release, verify on iOS 18 and the current SDK, small iPhone and large iPhone, standard text and AX3/AX5, Reduce Motion, VoiceOver.

- Trail: current stop and Pip stay visible; current challenge remains above expanded map, all 60 steps and summit correct; check contrast of drawn marks and no clipping at AX sizes. No permanent ambient loops. Canvas art remains prototype until visual review. 
- Privacy: on real device test Face ID success, denial, cancellation, passcode fallback, no passcode, lockout, app switching, device lock, interruption during enable/disable/unlock, relaunch, and background/foreground. Verify app switcher previews and modal surfaces do not reveal notes or progress. The conservative gate replaces inactive content while enabled, so unsaved view-local drafts and navigation may be discarded; review this UX before release. Verify Files picker and share sheet behavior with lock enabled. No promise of screen-capture prevention.
- Recovery: use disposable fixtures only. Verify healthy file, corrupt file, unknown future version, invalid backup, protected file inaccessible while device locked, interrupted write, explicit confirmation, and retention of exact original bytes. Retained damaged files may contain sensitive information; a user-visible management/deletion flow is required before release. Export is unencrypted.
- No device authentication permission at first launch; only via opt-in. Backup cannot change lock setting.
- Do not infer release readiness from CI alone.

- Brand typography: verify registered PostScript names and variable weights on iOS 18/current SDK, AX1–AX5, fallback when a font is unavailable, and glyph coverage in future localized languages. Posters: verify 1080×1920 export, image share sheet, no path or notes in artwork, and privacy gate behavior during sharing.

- StoreKit: proposed IDs need App Store Connect configuration; local StoreKit configuration and sandbox test accounts still required. Test purchase, pending approval, cancellation, restore, subscription expiration, refund/revocation, unknown and unverified transactions, offline startup, entitlement changes between begin/complete, and availability when no products returned. Verify localized prices, terms, privacy policy link and actual subscription management before release. No production purchase configuration performed.
- Reminders: test opt-in, denial, Settings change, time update (one pending identifier only), disabling and delivered-notification removal, travel/DST, locked-device notification text, and relaunch. No permission request during onboarding.
