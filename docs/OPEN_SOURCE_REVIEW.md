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

# Second list (2026-12-15)

Same rules and method as above. Before judging, the concrete claims were checked against BoldShift's code:

- **App Shortcuts phrases** (the pitfall App-Intents-Agent-Skill checks for): all three phrases in `Intents.swift` already include `\(.applicationName)`.
- **Encryption at rest** (journ's AES-GCM): `progress.json` is written with `.completeFileProtection`, so iOS encrypts it while the phone is locked. App-level encryption would add nothing.
- **Pip's animation loop** (Void's `LogoView`): `PipView` already uses `TimelineView(.animation(paused:))` and stops under Reduce Motion.

## Worth doing

| Idea | Why | Source of the idea |
| --- | --- | --- |
| **Debug-only launch arguments that seed a state** (`-seed campLimit`, `welcomeBack`, `summit`, `recovery`), written to a scratch store in Debug builds only | Every simulator check of a moment currently means hand-editing `progress.json` in the app container. A seed is faster, repeatable, and could later drive snapshot tests. It's our own code, and Release builds are untouched. | alexpmarkovski-cloud/Journal_app (`--seed-sample`) |

## Product decisions surfaced by the list

| Question | Detail |
| --- | --- |
| **When does a day roll over?** | It's midnight now. Finish a step at 23:30 and the next one opens at 00:00, half an hour later. A 3 AM rollover (unbroken) keeps late evenings in "today" and better fits one step a day. It changes `DayPolicy` in the core, so it belongs to ChatGPT, with tests. |
| **Should progress survive a new iPhone?** | `ProgressStore` sets `isExcludedFromBackup = true`, so iCloud and Finder backups skip `progress.json`. Moving to a new phone loses the climb unless the person exported a JSON backup. That's private, but it's a nasty surprise. Either include the file in device backups (it's still encrypted on the device), or say clearly in Backup and restore that progress doesn't move with the phone. |
| **A "steady your nerves" beat before a step?** | Breathing apps (Equilibrium, Tarn, Breathy) suggest a short paced breath before a real-world step. That's a content and product idea, not code to adopt. |
| **More Shortcuts actions** | open-habit's actions ("Get today's progress", "Add a note") hint at "Mark today's step done" and "What's my step". Build them together with the widget / Live Activity work, because they share the same intents. |

## Already covered or skipped

| Project | Verdict |
| --- | --- |
| Game-Level-SwiftUI-Demo, SwiftFlow, open-swiftui-animations | The trail, map of camps and motion tokens exist. A Duolingo-style path is explicitly against the brand. |
| LRStreakKit, oasis, GameCenterKit | Streaks and badges are ruled out. Game Center needs an account and is public. App Group sharing gets designed with the widget target (the core rule: widgets are read-only until cross-process writes are coordinated). |
| ShipSwift charts, Almanac, CalendarHeatmap, OpenFoodJournal grid | `MonthCalendar` exists and was just made large-text safe. |
| journ, Journal_app (SQLite FTS5), OpenFoodJournal (merging restores) | One JSON file is enough at 60 steps a path. Restore replaces on purpose, after a confirmation. |
| AppReview, Equilibrium's review gate | Done: Apple's prompt at Camp 2+ and the summit, once per version (Apple also caps it at 3 a year). |
| AppFeedbackKit | It sends feedback over `URLSession` to a server, which breaks the local-only promise. |
| swift-markdown-ui, swiftui-components, IOS18-SwiftUI | No Markdown content. Rating chips and tags already exist in the design system. |
| swift-service | The core is pure and takes `today` as input. Dependency injection would add a layer without adding value. |
| MicYou-iOS, SwiftDataSiriKitDemo, grepp, Void | Read them when the widget / Live Activity target starts. grepp's on-device Foundation Models idea needs iOS 26 and fits `BUILD_PLAN.md`'s "later: optional on-device model". |
| cvs-health a11y techniques, apple-accessibility-skills, swift-ios-skills, App-Intents-Agent-Skill | Guides and agent prompts, not code. The good-versus-bad accessibility examples are worth reading during the VoiceOver pass. Running a third-party analyzer means downloading and running unreviewed code, so read it first. |
