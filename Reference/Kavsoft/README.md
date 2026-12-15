# Kavsoft components: review for BoldShift

Source: the 49 Kavsoft SwiftUI samples in `~/Documents/SwiftUI (BoldShift x Kavsoft)` plus a second batch of 18 from `~/Downloads`, reviewed 2026-12-14 against `DESIGN.md` and `BUILD_PLAN.md`. Ten of the second batch were byte-for-byte the same as the first (AlertDrawer, AnimatedKeyPad, AnimatedTabBar, CustomMenu, GlassMenuEffect, GlassMorhpingEffects, iOSStyleOnBoarding, MailSwipeActions, MorphingTabBarEffect, SystemTray), so their verdicts stand. Eight were new.

The adopted samples are copied here unchanged (their `ContentView.swift` renamed `Example.swift`). They are **reference code, not part of the app target**. Each one is adapted into `DesignSystem/` or its feature folder in the build phase listed below, then the copy here can be deleted.

## Rules for adapting any of these

Every adapted component must, before it lands in the app:

1. **Run on iOS 18.** Most samples target iOS 26 or 27. Wrap `glassEffect`, `GlassEffectContainer`, `ConcentricRectangle` and other new APIs in `if #available(iOS 26, *)` with the material fallback from `DESIGN.md` §2.
2. **Use our tokens.** Replace `.system(size:)`, `.red`/`.blue`, raw `.spring`/`.easeInOut`, `DispatchQueue` timers and `onTapGesture` with `Typography`, `Palette`/`PathTheme`, `Motion`, `Task.sleep` with cancellation checks, and `Button`.
3. **Route haptics through `.haptic`.** `TWTextEffect` drives `CHHapticEngine` directly and `CDialog` uses `.sensoryFeedback`; both must respect the in-app haptics setting.
4. **Respect Reduce Motion.** Every looping or celebratory animation needs the static branch from `DESIGN.md` §8.4.
5. **Pass `design_lint.py`** with 0 problems and keep copy in BoldShift's voice (no lorem ipsum, no "iJustine").

The owner explicitly directed that this repository remain public and retain these reference samples. Verify applicable redistribution terms with the author; this note does not create a third-party license. Keep references outside app targets.

## Adopted (12)

| Sample | What it does | Where it goes in BoldShift | Phase | Adaptation notes |
|---|---|---|---|---|
| **BPConcentricRectangle** | `ConcentricRectangle` back-ported to iOS 17+ | Concentric corners on cards, trays and sheets on iOS 18–25 (`DESIGN.md` §5.2) | 1 | Becomes `DesignSystem/Concentric.swift`. Use the system shape on iOS 26+. |
| **SystemTray** | Floating "tray" sheet inset from the screen edges, iOS 17+ with iOS 26 styling | Small decisions: gentle version, use a streak freeze, Need more support?, Trail/Map tips | 1 | One `TraySheet` modifier. Radius from `Metrics`, `.regularMaterial` fallback, drop the mock `Data.swift`. |
| **SheetsPort** | iOS 26-style floating sheet on iOS 16.4–25 | The Day 1 paywall (Q4) and the completion card if it moves into a sheet | 1, 7 | Pairs with SystemTray: SystemTray for compact trays, SheetsPort for full sheets. Keep the system sheet on iOS 26+. |
| **DynamicIslandToast** | Toast that grows out of the Dynamic Island, falls back on devices without one | "+50 XP", "Streak freeze used", "Sam sent you a spark" | 4 | Swap SF symbol colours for `gold`/`ember`/`freeze`, copy from `DESIGN.md` §11, VoiceOver announcement, `smooth`/`celebrate` motion. Test on iPhone 16e (no island). |
| **BFireworks** | `Canvas` + `TimelineView` firework bursts | Camp reached (every 7th day), once per camp (`DESIGN.md` §8.3) | 4 | Make it one-shot (it loops forever), use path colours + gold, switch `.plusLighter` to normal blending (invisible on our light sky), cap at about 3 bursts. Reduce Motion: static "Camp reached" badge. |
| **RecorderUI** | Hold-to-record mic with slide-to-cancel and timer | Voice note on the completion card (Q2) and "Hold to talk" in Rehearse (Q11) | 4, 10 | Keep only the record button, slide-to-cancel and timer. Drop the chat text field and menu. 30 s limit, on-device transcription. |
| **TWTextEffect** | Typewriter text with a caret and per-character haptics | Pip's speech bubbles, the "Building your climb…" step, Pip's lines in Rehearse | 3, 6, 10 | Single message, not a rotating loop. Shorter timings (about 0.6 s per bubble), haptics through `.haptic` and off by default for bubbles. Reduce Motion: text appears at once. |
| **CompactNotificationView** | Animated stack of sample notifications + "Enable" / "Maybe later" | Notification permission priming, onboarding step 6 (`DESIGN.md` §10.5) | 6 | Sample notifications become Pip's reminders ("Pip's waiting at Day 4"). Replace the image assets with Pip. Primary button = path Action colour. |
| **HView** | Spotlight coach marks with a cut-out over any view | One-time tips after Day 1: the Trail/Map toggle and the Gentle version link | 6 | At most two tips, shown once, never before the first win. Dim with `ink` at 60%, VoiceOver reads the tip. |
| **DynamicHeightSheet** | Sheet whose height follows its content and animates when the content changes (iOS 16+; only the demo uses glass) | Fold into the `TraySheet` built from SystemTray, so trays fit their content: the gentle-version tray growing into its confirmation, the freeze tray, the support sheet | 1 | Use `DynamicSheet`'s height tracking inside the tray; drop the demo's `TrayView` and its brand logos. Height changes use `Motion.smooth`. |
| **OrderLatte** | App Intents with interactive snippets: choices, confirmations and buttons inside Siri / Shortcuts / Spotlight results | "What's my BoldShift challenge?" → a snippet with today's challenge, "Start" and "I did it"; "Use a streak freeze" from Shortcuts | 9 | Snippet intents need iOS 26: on iOS 18–25 ship a plain `AppIntent` that opens the app on today's challenge. Same `Progress` store as the widgets. Copy in BoldShift's voice. |
| **CDialog** | Hold-to-confirm dialog for destructive actions | "Reset progress" only; switching paths is non-destructive in You | 8 | Tint `ember` is wrong here (streak only): use system red for destructive. Hold duration 1.6 s via `Motion`. Money App's `HoldToConfirmSheet` phases are a good model. |

## Status in the app (2026-12-15)

All twelve adopted samples are now adapted into the app (`DesignSystem/Components.swift`, `DesignSystem/Dictation.swift`, `Intents.swift`): tray (SystemTray + DynamicHeightSheet + concentric corners; the system sheet is the tray on iOS 26+), floating sheets before iOS 26 (SheetsPort), Pip-spark toast in its own pass-through window (DynamicIslandToast), typewriter Pip lines (TWTextEffect), hold to erase (CDialog), one-shot camp fireworks (BFireworks), one-time Climb tips with ShowcaseView-style anchors (HView), reminder primer (CompactNotificationView), on-device hold-to-dictate (RecorderUI) and an "Open today's step" App Shortcut (OrderLatte; interactive snippets wait for iOS 26). Not used: the private device-corner-radius lookup in BPConcentricRectangle.

## Third batch (2026-12-14): 11 samples, 1 kept

HView was the same file as before. Of the ten new ones, only **ShowcaseView** improves something we already have; it is kept as a companion to HView, not a replacement.

| Sample | Verdict | Why |
|---|---|---|
| **ShowcaseView** (copied) | Improves HView | Places the coach-mark spotlight with `anchorPreference` / `overlayPreferenceValue` instead of HView's global frames, so the cut-out stays aligned inside sheets, scroll views and on rotation, and it dims the tab bar while showing (`TabTintAdjustment`). When the two one-time tips are built (phase 6), keep HView's title + description card and use ShowcaseView's anchor technique for positioning. Add a VoiceOver announcement; neither sample has one. |
| InAppNotifications | Redundant | Window-overlay notification with swipe to close; DynamicIslandToast (adopted) already does this, including swipe to dismiss and devices without an island. |
| DynamicIslandAnimation | Redundant, older | iOS 16 version of the same idea as DynamicIslandToast. |
| SequencedAnimation (RollingText) | Downgrade | Hand-rolled rolling digits; SwiftUI's `.contentTransition(.numericText())`, which `DESIGN.md` already uses, is native and accessible. |
| 3DGestureCard | Not now | Drag-to-tilt product card. A tilt on the camp poster would be decoration; if ever wanted, Money App's motion-based `DeviceTilt` (Reduce Motion aware) is the better pattern. |
| ElasticScroll | Skip | Rubber-band spacing between rows (Messages style). Pure decoration, extra motion, no BoldShift list needs it. |
| ATIndicators | Skip | Animated indicator for swipeable tab pages; BoldShift has no paged tabs, and Journal filters are chips. |
| BankAppAnimation, CardAnimation, CardCreation | Skip | Banking and payment-card screens with no BoldShift counterpart. |

## Maybe later (copied for reference; revisit when the screen is designed)

| Sample | Possible use | When |
|---|---|---|
| **HCalendarView** | Week strip to browse journal entries or the streak history | Journal / You tabs (phase 8), once mocked |
| **TruncationEffect** | Expand / collapse long journal reflections | Journal (phase 8) |
| **FWTransition** | Flip a badge to see how it was earned | Badges tab (phase 8), if badges get a detail view |
| **ATPicker** | Appearance picker (light / dark / system) | When dark mode ships |
| **LoopingCards** (iOS 16+ and iOS 18 versions) | Swipeable looping card stack | A gallery of earned camp posters on the Badges tab, if that's how Badges ends up designed (use the iOS 18 version, which uses `Group(subviews:)`) |
| **AMPlayer** | Mini-player pattern: while a timed challenge runs, the today bar becomes a mini timer that expands to a full-screen timer, alongside the Live Activity | Phase 4, if the challenge timer stays in-app |
| **TelegramHeader** | You tab: a big Pip and your stats that shrink into a compact header as you scroll | You tab (phase 8), once mocked |
| **MailSwipeActions** | Swipe actions on journal cards, only if the Journal is a custom card layout. With a `List`, use the system `swipeActions` instead. | Journal (phase 8) |
| **StickyHeaderList** | Sticky month headers, only for a custom Journal layout. With a `List`, use the system's sticky `Section` headers instead. | Journal (phase 8) |
| **VersionAppCheck** | Looks up the App Store version and prompts to update | Only if a release ever needs users off an old version (for example a data migration). Not in v1: the App Store updates apps automatically. |

## Not used (and why)

| Sample(s) | Reason |
|---|---|
| AnimatedTabBar, CXTabBar, FXTabbar, MorphingTabBarEffect, SafariBottomBar | `DESIGN.md` §9 uses the system tab bar (glass on iOS 26+). A custom tab bar adds upkeep and loses native behaviour. |
| GSControl, VerticalSC | The Trail/Map toggle is two icon segments; a scrolling text segmented control is overkill. A plain two-button pill with `matchedGeometryEffect` fits better. |
| LGToasts, SToasts, MToasts | One toast system is enough: DynamicIslandToast. LGToasts is iOS 26-only, SToasts stacks (we never show several at once), MToasts is a macOS style. |
| iOSStyleOnBoarding, ASplashScreen | Onboarding is a quiz → reveal (Q9, Q10), not a screenshot tour. An animated splash delays the first win; launch should be instant. |
| GlassMenuEffect, GlassMorhpingEffects, CustomMenu, ToolBarCustomizations | Glass experiments and menus with no matching surface. The view toggle and sheets cover our glass. |
| MView | Morph between two views with blur. Pip's expressions will be animated in Rive, and the other transitions are covered by `Motion`. |
| AlertDrawer, SheetInteraction | CDialog and SystemTray already cover confirmations and small sheets. |
| AppleTVCarouselView, AppleStoreTabScroll, BooksHeroEffect, PhotosTransition, Map_Carousel, ImageColorBackground, CPPicker, TFPhotoPicker | Media, store, map and photo-gallery patterns BoldShift doesn't have. The journal photo uses the system `PhotosPicker`. |
| ReorderableAPI, Sortable Grid, CustomScrollInteraction | Reordering, grids and scroll behaviours with no screen in the app. |
| AnimatedKeyPad | Number entry keypad; BoldShift has no number input. Changing numbers use `.numericText()`. |
| CustomGlassTabBar | A `UISegmentedControl`-based glass tab bar. Same reason as the other custom tab bars. |
| PayWall-StoreKit | Built on `SubscriptionStoreView`, which can only sell subscriptions. BoldShift's paywall (Q4) sells the weekly plan **and** the Lifetime non-consumable on one screen, so it is a custom StoreKit 2 view; Money App's `PurchaseManager` is the closer model. |
| RatingHelper | Shows a custom "Would you like to rate the app?" alert before Apple's prompt. Use Apple's `requestReview` directly instead, at a proud moment (after the first camp poster, at most once per version), without a pre-prompt. The rule is in `BUILD_PLAN.md` phase 11. |

## Fourth batch: Dynamic Island (2026-12-14)

| Sample | Verdict |
| --- | --- |
| DynamicIslandToast | Already adopted: the pass-through toast window in `Components.swift` (`toastHost`). |
| DynamicIslandAnimation | Skip. An in-app banner that grows out of the island; our toast already covers in-app messages, and a fake island breaks on phones without one. |
| DynamicProgressView | Skip. Draws a fake island over the real one with hard-coded positions; fragile across devices and rotation. Nothing in BoldShift needs a long progress bar. |
| LiveActivities | **Adopt the idea, with Apple's API.** A real Live Activity (ActivityKit + a widget extension) is the right way to use the island. Use cases in `HANDOFF.md`. Rewrite it fresh; the sample predates interactive buttons (App Intents, iOS 17). |
