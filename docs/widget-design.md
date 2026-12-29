# Widget design

**Status, 2026-12-29:** the generic widget is built in small, medium and two Lock Screen sizes (DESIGN.md 10.4). The progress version below still needs the owner to register an App Group.

## Decision
Use one small Home Screen widget with a generic practice prompt by default. No lock-screen widget initially. An opt-in progress variant can be considered later; never reveal the chosen path, mood, notes, personal exercises, check-ins, entitlement or exact timestamps.

## Implementation boundary
- WidgetKit target and app-group identifiers require verified developer-team ownership, capability provisioning and signing configuration. No group identifier has been registered and no extension has been added.
- First version can use a static timeline and open the app through its normal launch path. No access to ProgressStore, no duplicate writer, no entitlement or authentication bypass.
- If progress is enabled later, use a versioned minimal snapshot containing only an opt-in flag and bounded completion count, published after durable save by the app. Default to generic content on absent/invalid/stale snapshot. Never store the main profile in the group.
- On app-lock enable, explicit erasure or opt-out, invalidate the snapshot before requesting WidgetCenter reload. OS-managed cached widget images may persist; do not promise immediate redaction. A generic-only widget avoids this disclosure risk.
- No completion from widget in v1. Opening the app respects authentication and current StoreKit/clock state.
- Verify signed extension, snapshots on Home Screen, lock/app restart, erase, stale timeline, deep-link handling, AX and small layouts. No external dependencies.

Owner decision needed before adding provisioning: actual Apple developer team and intended app group. No need to delay primary app development.
