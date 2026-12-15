# Open-source review (2026-12-15)

About 70 GitHub projects were suggested for BoldShift. Each was judged against what the app already has and the project's rules. **None was adopted.** The rules that decide most cases:

- `AGENTS.md`: no new runtime dependencies without owner approval. `BUILD_PLAN.md`: zero dependencies.
- The app already has its own working versions of most of what these projects offer.

The verdicts come from each project's described scope and what is known about it. No project was cloned or run. Before adopting anything, first confirm it exists, check its licence and look at its last release. Several names on the list couldn't be vouched for.

## Worth doing, without importing anyone's code

| Idea | Why | Source of the idea |
| --- | --- | --- |
| **StoreKit configuration file** (`BoldShift.storekit` with `com.dantopspin.boldshift.pro.monthly`, auto-renewable, and `com.dantopspin.boldshift.pro.lifetime`, non-consumable), set in the scheme's Run options | Plans never load on the simulator, so the paywall's plan rows, purchase and restore flows have never been seen. It's an Xcode file, not a dependency. This is the release gate "StoreKit sandbox testing". | launchpaywall-ios, HabitFlow, Purpl-Swift (all only as examples of a `.storekit` file) |
| **Snapshot tests for Dynamic Type and accessibility** (pointfreeco/swift-snapshot-testing + cashapp/AccessibilitySnapshot) | These would lock in the largest-text fixes and render VoiceOver labels onto images. They are test-only and never ship, but they need an Xcode unit-test target for the app and owner approval for a test dependency. | Both are real, maintained projects. The best fit on the list. |

## Decisions for the owner and ChatGPT, not for now

| Project | Verdict |
| --- | --- |
| yonaskolb/XcodeGen | Would end hand-edited `project.pbxproj` and make the widget target easier. But it changes how everyone builds the project, so agree on it together first, ideally right before adding the widget target. |
| Periphery | A dead-code scan to run once before release. It's a tool, not code. Fine to run locally whenever needed. |
| rive-app/rive-ios | `BUILD_PLAN.md` already lists Rive as "Later". Pip's seven moods are drawn in SwiftUI and work. Reconsider only if a designer makes a Rive Pip. |
| open-spaced-repetition/swift-fsrs | Would schedule the "worth another try" revisits. The core already suggests revisits, and timing them is a product decision. |
| YarnSpinner, wildwinter/dink | Content pipelines. Relevant only if rehearsals grow into branching scripts, or if reviewers need the curriculum outside JSON (the curriculum review gate). |

## Already covered in the app (skip)

| Need | What BoldShift already has | Suggested projects |
| --- | --- | --- |
| Sparks and celebrations | `SparkBurst`, `CampFireworks`, the `Hop` keyframes, Pip's moods, Reduce Motion branches | Vortex, Pow, ConfettiSwiftUI, Inferno (Metal shaders are more than a flat-coloured flame needs) |
| Toasts above sheets | `toastHost` with a pass-through window (from Kavsoft) | michael94ellis/ToastWindow, Mijick/Popups |
| Sheets and moments | One sheet enum per screen, `traySheet`, `floatingSheetStyle` | PresentationKit, Mijick/Popups, lucaszischka/BottomSheet, CardStackView |
| Hold to confirm | `HoldToConfirmButton` with haptics | SwiftUI-Motion-Library |
| Haptics | `.haptic` on Apple's `sensoryFeedback` | HapticsManager, SwiftfulHaptics (CoreHaptics pattern packs are more than needed) |
| Coach marks | `coachMark` / `coachMarks` | SSCoachMarks |
| Rehearsal chat | `RehearsalView` on `RehearsalSession`, `PipBubble`, `TypewriterText` | SwiftUIChat, SwiftyChat, exyte/Chat |
| Onboarding | `OnboardingView`, the reminder primer | OnboardingKit (both), ConcentricOnboarding, OnboardingAnimationSwiftUI |
| Calendar | `MonthCalendar` (one month, sparks, large-text safe) | HorizonCalendar, DateGrid, ElegantTimeline |
| Privacy lock | `PrivacyLock`: Face ID / passcode, and the app is covered in the app switcher when locked | swift-biometric-app-lock, BiometricAuthentication |
| Reminders | `Reminders.swift` with one daily reminder | NotificationManager |
| Dictation | `Dictation` / `DictationButton`, on-device | SoundPulseButton, WalkWrite (whisper.cpp is far more than needed) |
| Persistence and recovery | `ProgressStore`: versioned atomic JSON, recovery copies, the recovery screen | CodableDatastore |
| Time in tests | The core takes `today` as a day number, so tests are already deterministic | swift-clocks |
| State machines | Explicit enums; `RehearsalSession`, `PathProgress` | swift-state-machine, FrenchKit2022_HandsOn |
| Design tokens and contrast | `DesignSystem`, `design_lint.py`, `test_contrast.py` | design-foundation, SwiftUI-Design-System-Pro, SolidDS, StepperView |
| Ambient sky | `TrailScene` with three landscapes by camp | FluidGradient |
| Sound | None, by choice (calm, often used in public) | AudioManager |

## Reference only, when the widget / Live Activity target starts

Read these, don't copy them: pawello2222/WidgetExamples (WidgetKit, interactive App Intents, Live Activities), and banghuazhao/ai-prompts or brittanyarima/Steps for how a shared target serves both the app and an extension. The use cases are in `HANDOFF.md` (Dynamic Island). Fake island animations (Dynamic-Island-SwiftUI-Demo) are skipped, for the same reason as Kavsoft's.

## Not relevant

Gamification engines and habit trackers (gamified, gamification-engine, HabitFlow, habit-diary, FocusBar, kado, habit-tracker-ios, Step-by-Step, PersonalLog, okmoz/Habit, Mood_Journal, Breathy, Meditative-Medicine1, Aureus): whole apps with different rules (streaks, XP, badges). BoldShift's rules (no streak punishment, sparks as accumulated courage) are already decided. awesome-swiftui-libraries and swiftui-microinteractions are lists and guides, not code to adopt.
