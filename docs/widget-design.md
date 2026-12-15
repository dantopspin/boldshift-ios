# Widget and Live Activity (prototype target)

The Home Screen widget is generic and read-only. No App Group, timeline database, user profile access, shared storage, purchases, microphone, network, or write AppIntent. The extension compiles only PracticeActivityAttributes and its own UI. It opens boldshift://climb; the normal app entry point and authentication remain authoritative.

The app may explicitly start a generic local ActivityKit activity from Off you go after the attempt is saved and current, entitlement rechecked, and app lock disabled. No sensitive content is passed, even if the user opts in. ActivityAttributes contain a random activity ID and expiration only. Stop from You or the start flow. Successful completion, changed attempt/path, restore, erase, app lock enable, or app relaunch reconcile/end it; foreground entitlement/clock change reconciles. It becomes stale after one hour or home midnight, whichever is earlier. iOS owns rendering and activity lifetime when the app is suspended or killed; do not promise exact background removal. A stale surface says Open BoldShift. No push server, no remote update, no direct completion, no private cue card or countdown until privacy and timing policy are separately validated.

The widget uses native system typography/adaptive styling because it is independent of the app's font and path-specific palette. A generic flame is a placeholder for a separately approved small Pip asset.

The extension target is configured with the existing project team and proposed bundle ID com.dantopspin.boldshift.widget; no claim it is registered/provisioned. Requires Xcode build, actual signing, installation, widget gallery check, Live Activity real iPhone test, lock/erase/restore/expiry/race audit, warm/cold URL route and accessibility. No new runtime dependencies. Do not write progress from an extension.

A stop request invalidates an in-flight start even while ActivityKit is ending an older activity. No exact expiry dismissal guarantee. Native target is unverified; the existing developer team and proposed extension bundle ID must be validated on device.
