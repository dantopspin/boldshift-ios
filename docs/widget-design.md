# Widget design

**Status, 2026-12-29:** optional progress projection implemented. Signed App Group provisioning and physical-device verification remain release gates.

- Native small and medium Home Screen and circular/rectangular Lock Screen widgets. Default is the generic Pip shortcut. The Lock Screen always stays generic.
- You → Preferences → Sparks on the widget is opt-in, and the app asks about it once. The main app is the sole writer of a bounded versioned snapshot shared through `group.com.dantopspin.boldshift`. It contains generation time, saved home-day boundary, the number of sparks (steps and brave moments), and whether a step was completed today. No path, exercise identity, notes, photos, ratings, entitlement or profile.
- Snapshot file is atomically written, protected and excluded from backups. The app publishes after durable profile updates and refreshes when returning to foreground. Home-day completion state expires at the saved day's boundary; all personalisation expires after 48 hours. Missing, invalid, future-generated or expired file renders generic.
- If the snapshot can't be written, the widget goes back to the generic shortcut, the person's choice is kept, and the app tries again at the next saved step or opening. It says so once.
- Opt-out, app-lock enable and erase invalidate the snapshot and request a WidgetKit reload. Cached images can temporarily persist; the settings and privacy copy disclose that. Re-enabling app lock later never automatically opts the person back in.
- No background progress writes or purchase/authentication bypass. Tap opens the protected application through the existing deep link.
- Register/enable `group.com.dantopspin.boldshift` on Apple developer team 4FUGKH9SC7 for both app and widget App IDs, then regenerate signing profiles. A missing container makes the toggle unavailable; signed app/extension builds must be tested.
- Device checklist: generic before opt-in; opt-in progress at 0/1/180 sparks; complete in app; midnight, expiry, reboot, lock enabled, opt-out, erase, redaction, VoiceOver, large text, light/dark/tinted Home Screen, the one-time question after adding the widget. Check cached snapshot timing and open into the locked app. No package dependencies.
