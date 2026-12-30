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

# Third list (2026-12-15): Climb screen notes and more projects

## The screen notes, checked on the simulator

| Note | Verdict |
| --- | --- |
| "Ask a Simple Que…" is cut off in the Next chip | **True, fixed.** The chip wraps to two lines and stays clear of the stop below. |
| The blue trail behind the tab bar hurts the labels | **Not needed.** It's the system `TabView`, whose glass adapts its own contrast; the labels read cleanly over the trail on the simulator. A fade under it would hide the walked line, which is the sparks idea. |
| Make "Gentle version suggested" morph the card in place | **Skip.** The step sheet already shows all three versions side by side with the suggestion marked. Morphing the card would duplicate it in a cramped space. |

## Adopted, natively (no library)

| Idea | Done | Suggested by |
| --- | --- | --- |
| A counter that ticks over | The sparks chip uses `.contentTransition(.numericText(value:))` with `Motion.smooth`, fading instead under Reduce Motion | RollingCounter, AnimatedNumber (both re-implement what SwiftUI has built in) |

## Ideas for later, no code needed from these projects

| Idea | Note | Suggested by |
| --- | --- | --- |
| Tap a stop or the camp tent to peek at its title | The trail's stops aren't tappable today. A native `.popover` with `.presentationCompactAdaptation(.popover)` would do it, with VoiceOver labels on each stop. A product call: it adds interaction to a calm screen. | aheze/Popovers |
| Pip reacting to your voice in a "say it out loud" part | Goes with mockup 23 (speak, or stay silent), which waits for the backend. AVAudioEngine metering covers it, and nothing is recorded. | swiftui-microphone, SpeechRecognition |
| App Store screenshots | The new `-seed` launch states plus `simctl io screenshot` already make them repeatable. ShotKit isn't needed. | ShotKit |
| Deep links from widgets and Shortcuts | Design with the widget target. The app has one `TabView` plus one sheet enum per screen, so a coordinator package would be heavier than needed. | swiftui-navigation-coordinator, RouteKit |

## Skipped

| Project | Why |
| --- | --- |
| swiftui-sky, LookingGlassUI, AnimatingMeshView, MorphingShapes | The trail already has a drawn sky and three landscapes. Gyroscope parallax, shimmer and living gradients add constant motion and battery use to a screen meant to feel calm. |
| swift-bubble-view | Pip's bubble and tail already exist in the design system. |
| LiquidGlassTabBars, union-tab-view | The system tab bar gets Liquid Glass, VoiceOver and Reduce Transparency for free. A custom bar would lose them. |
| SwiftMotion, purposeful-ios-animations (DuoLoading), nexu-io duolingo DESIGN.md, spring/morphing buttons | `PressableButtonStyle` and the 4 pt lip exist. Duolingo look-alikes are against the brand. |
| FloatingBottomSheet, hero-animations, Card-Expansion-Animation, SwiftUI-Animations | Sheets and cards are native. Practice → rehearsal is a push, and matched-geometry heroes across a `NavigationStack` are fragile. |
| Sticker, Swiftetti, SwiftConfettiView | No badges (sparks, not collectibles). `SparkBurst` and `CampFireworks` already celebrate, with Reduce Motion handled. |
| StarRatingSlider, MMHeatmap | The completion rating is three chips (too easy, just right, too hard); stars would turn it into a score. The calendar shows sparks per day; intensity shading would rank days. |
| SwiftUIRatingPopups | Its "feedback shield" sends unhappy people to support and happy ones to the App Store. That's review gating, which App Store Review Guideline 5.6.1 doesn't allow. BoldShift uses Apple's own prompt. |
| lottie-ios / LottieUI | Same verdict as Rive: Pip is drawn in SwiftUI. Reconsider only with designer-made animation files. |
| iOSAppTemplates | Whole-app templates with streak screens. The recovery screen and You are already built. |

# Second look across all three lists (2026-12-15)

The first passes judged whole projects. This pass looked for small details worth borrowing, and checked each against BoldShift's code.

| Detail | Borrowed from | Finding | Result |
| --- | --- | --- | --- |
| Pause ambient animation in Low Power Mode | swiftui-sky | Pip's idle loop ran at 30 fps whenever Climb was open, even in Low Power Mode | **Built.** `PipView` pauses on `isLowPowerModeEnabled` and follows changes. Checked in code (the simulator can't switch Low Power Mode on). |
| Browse earlier months in the calendar | HorizonCalendar, DateGrid | Growth only ever showed the current month: earlier sparks were unreachable, and the calendar was empty every 1st | **Built.** Back and forward arrows to the month of the first step, with "n practised days" for past months. Checked with 60 seeded steps (October to December). |
| Replace a reminder by ID | NotificationManager | Already done: one fixed request ID, replaced on change | Nothing to do |
| Grace period before the lock asks again | BiometricAuthentication (`allowableReuseDuration`) | The lock asks again the moment the app goes to the background, for example after a quick trip to Settings to allow notifications | **Your decision.** It trades some security, and `PrivacySession` is core code. |
| Siri answers "What's my step?" without opening the app | open-habit | `OpenTodayIntent` always opens the app | **Later, with the widget work.** It needs the store readable from an intent, which is the same work. |

# Fourth batch (2026-12-15): four Kavsoft samples and a list

Several items look aimed at a finance app (bank cards, card input, a stablecoin island). They may suit Koppi, not BoldShift.

## Kavsoft samples (code read)

| Sample | What it is | Verdict |
| --- | --- | --- |
| BoomerangCards | A swipe-up stack of image cards that flips the top card to the back; timing done with chained `DispatchQueue` delays, no Reduce Motion | Skip. BoldShift has no card deck, and the timing chain would break the motion rules. |
| Card Animation | A bank-card wallet: tap a card, it rotates and expands (`matchedGeometryEffect`); "Total Amount Spent" | Skip. Finance UI. |
| GlassMorphismNew | Glass card made by changing a `UIVisualEffectView`'s internal blur radius and saturation | Skip. It relies on private internals. iOS 26 Liquid Glass replaces it, and the rules keep glass on controls, not content. |
| LiquidTransition | A flashcard that expands with a liquid wave; needs Lottie | Skip. It needs Lottie (declined earlier), and BoldShift has no flashcards. |

## The list

| Project | Verdict |
| --- | --- |
| FlowStack, MatchedGeometryExamples, FromMatchedGeometry, Card-Expansion-Animation, appstore-card-transition | iOS 18 has the zoom push built in (`.navigationTransition(.zoom)`). **Not used for Practice → rehearsal on purpose:** the zoom adds a swipe-down dismiss that would skip the "Leave rehearsal?" tray (mockup 15), and iOS 18 can't turn that gesture off. Reconsider at an iOS 26 minimum, if that gesture can be disabled there. |
| tigi44/LiveActivitiesExample, barisozgenn/DynamicIsland | Reference for the widget / Live Activity work (compact, minimal and expanded layouts). Read, don't copy. |
| Dynamic-Island-Toast, IslandAlertsForSwiftUI, Dynamic-Island-SwiftUI-Demo, RN stablecoin island | Skip. The toast already uses a pass-through window above sheets. Fake islands break on phones without one, and the React Native one is the wrong stack. |
| CardMotion-SwiftUI, AnimatedCardInput, SwiftUI-Animations (bank card) | Skip. Finance UI. |
| StreamiOSChatSDKPrototyping, Glasskit, SwiftMotion, SwiftUI-Motion-Library, CoolSwiftUIAnimations, open-swiftui-animations, motionary | Skip. The system gives Liquid Glass to controls; the motion tokens and the existing celebrations cover the rest. |
| surface-forge, Sticker, ButterKit, Shiny, SwiftUIShaders, Inferno | Skip. Holographic foil and tilt need collectibles, and BoldShift has none (sparks are courage, not prizes). Constant gyroscope motion goes against a calm screen. |
| SwiftUI-Shimmer, swiftui-very-lazy, ShimmerFX | Skip. Progress is local and loads instantly. The one network wait (plans) can use SwiftUI's own `.redacted(reason: .placeholder)` if a skeleton is ever wanted. |

# Web research: path, motion, gentle gamification (2026-12-15)

## Built

| What | Source | Result |
| --- | --- | --- |
| Pip's words fade and settle in, letter by letter | Apple, WWDC24 "Create custom visual effects with SwiftUI" (`TextRenderer`, iOS 18) | `TypewriterText` draws with a `GlyphReveal` renderer instead of growing a substring: the layout is final from the first frame, each glyph fades and rises 2 pt, the full text is shown at once under Reduce Motion, and VoiceOver reads the whole line. Used by every Pip bubble. |

## Proposed

| Idea | Why | Source |
| --- | --- | --- |
| **The walked line draws itself.** Built 2026-12-15: when today's completion card closes, a blue segment grows from the platform to the stop where Pip rests (`WalkedSegment`, an animatable trimmed `Shape` over the canvas, `Motion.walk`). It grows on close because the card covers that stretch while it is up. Reduce Motion shows it finished. Checked on the simulator with a slowed build. | Each finished step visibly extends the path. | Apple's SwiftUI path tutorial (`trim(from:to:)`); "Animating along a SwiftUI Path" (jackpal) |
| **Expect vs. how it went.** Before a step, one optional tap: "How hard do you think it'll be?" After, the existing rating. Growth can then show "Usually easier than you expected". | Exposure research (inhibitory learning, Craske et al. 2014) finds that the shift between what you expected and what happened drives learning. It's a mechanic that rewards trying, not streaks. It extends mockup 22 (comfort check-in) and the existing rating, and needs a core data change (ChatGPT's). | Craske et al. 2014; Pittig et al. 2022 on expectancy change |
| **Keep competition out, keep choice in** | A preregistered fitness-app experiment found that competition-based gamification raised stress while self-exploration didn't. A review of 50 self-determination-theory features stresses autonomy. BoldShift already does this (versions to choose, no leaderboards), so it's a rule to keep rather than a feature to add. | Lancaster preprint; arXiv 2402.00121 |

# Fifth list (2026-12-15): path motion and node states

Nothing adopted.

| Project | Verdict |
| --- | --- |
| SwiftUI-Lab path-follower `GeometryEffect` | Pip hops to the next stop on purpose (the `Hop` squash-and-stretch keyframes). Following the curve would turn the hop into a walk. The walked line now draws itself along the curve, which already carries "travelled". |
| adellibovi/SwiftUI-PathAnimations | Pip's moods change the face and arms, not the flame's outline, so there's nothing to morph. |
| Duolingo-style learning tree (VP0) | The winding node list is the look the brand rules out. Scrolling to the current step is already the trail camera and the glide. |
| gamificationTouchEvent gist | `PressableButtonStyle` already gives every button a press reaction, and the trail's stops aren't tappable (still an open product call). |
| RingOfCircles gist | Constant orbiting particles go against the calm trail and the Low Power Mode pause. `SparkBurst` and `CampFireworks` cover celebrations. |
| PierreJanineh-com/ProgressUI | `CampBar` covers camp progress. Rings on finished stops would clutter the trail. |
| ShipSwift animations | A general collection. Its typewriter text and confetti duplicate what's built. |
| Duolingo-style result and streaks video | Streaks are ruled out. |

# Sixth list (2026-12-15): release gates and engineering references

Checked against the code first:

- **StoreKit file hygiene** (dexduo): `BoldShift.storekit` isn't in the app target, so it never ships. Only the scheme's Run action uses it; Archive ignores it. Already correct.
- **Networking** (fen's offline-trust check): the app and core make no network calls; the only URL is the Terms link, which opens Safari.

## Built

| What | Idea from | Result |
| --- | --- | --- |
| "Last backup" date | pq-swift (last-backup timestamp) | Backup and restore shows the last export date or "Not yet" in gold, and the You row shows it too ("2 weeks ago"). Device backups skip BoldShift, so this is the only copy that moves to a new phone. Erasing data clears it. Checked on the simulator: "Not yet", then the date after a real export. |
| A "network" lint rule | zoharbabin/fen | `design_lint.py` rejects `URLSession`, `URLRequest`, `NWConnection`, `NWPathMonitor` and WebSocket use, and now also scans `Sources/` (the core). There's a test in `test_design_lint.py`. It protects the local-only promise. |

## Next, worth doing

| Idea | Why | Idea from |
| --- | --- | --- |
| A UI test target running Apple's `performAccessibilityAudit()` on each screen, opened with the `-seed` launch states | Automatically catches missing labels, small tap targets, clipped text and contrast for the accessibility gate. No dependency (XCTest, iOS 17+). It needs a new UI test target added to the project by hand. | Steady5063/iOS-Automated-Accessibility-Example-Lib |

## For the widget / Live Activity work

| Project | Use |
| --- | --- |
| danielyaa5/beckon | `NSFileCoordinator` reads and writes of a JSON file shared with a widget through an App Group. Needed before `progress.json` moves into an App Group, because `BUILD_PLAN.md` keeps widgets read-only until cross-process writes are coordinated. |
| 1998code/iOS16-Live-Activities | Notes on ending a Live Activity without push, sharing assets with the extension, and passing identifiers rather than data. |

## Skipped

| Project | Why |
| --- | --- |
| dropbox/StoreKitTestHelpers, StyleMate | Only useful once there are `SKTestSession` unit tests. Local StoreKit testing works from Xcode today. Revisit with a test target. |
| voiceover-a11y-auditor | `performAccessibilityAudit()` is Apple's own and covers it. |
| NotificationService | `Reminders.swift` already replaces its one request by a fixed ID, under strict concurrency. |
| recall-rail, RolePlayingCore, Clean-architecture-SwiftUI | Core architecture is ChatGPT's area, and `BoldShiftCore` is already pure, `Sendable` and tested. The append-only attempt log is worth mentioning to ChatGPT for revisits. |
| chain (XcodeGen + CI), EarLiLy, pq-swift's quests, level-map video | XcodeGen is still an open decision. Badges, XP and level maps are ruled out. |

# Seventh list (2026-12-15): accessibility audit and calm insights

## Built

| What | From | Result |
| --- | --- | --- |
| Automated accessibility audit | Apple's `performAccessibilityAudit()` (WWDC23); the blueprint suggested in this list | New `BoldShiftUITests` target, 10 screens opened with `-seed`, `continueAfterFailure = true`, one log line per issue naming the element. The first run found 32 issues; all are fixed and all 10 audits pass. Run with `xcodebuild test -scheme BoldShift`. |
| A gentle observation in Growth | LucasVilela/tend, MolodykhV/Plyne ("say nothing on weak signal") | One quiet line, only with enough data (5+ rated steps in the last 10, or 3+ gentle versions), never a grade, never about missed days. Examples: "None of your last 10 rated steps felt too hard." / "You've chosen the gentle version 4 times. Every one of them counts." It stays silent otherwise. |

What the audit found and what fixed it:
- The Map button only took taps on its 18 pt icon when unselected (clear background) → `contentShape(Capsule())`.
- The "Gentle version" link and "Need more support?" were 18 pt tall → 44 pt tap areas that keep the layout.
- Unpractised calendar days were 16 × 18 pt elements → whole-cell elements.
- The rehearsal bar was an 8 pt element labelled "Setup progress" → 44 pt, "Rehearsal progress, Part n of 3", and the duplicate "1/3" hidden.
- Welcome screen: the promise icons had no description → each row reads as one sentence. Icon tiles are hidden from VoiceOver everywhere, and the welcome Pip is labelled "Pip, a small flame".

## Skipped

| Project | Why |
| --- | --- |
| tend's in-memory launch arguments | The `-seed` launch states already do this, in a scratch folder. |
| Plyne's glass triad (Reduce Transparency, Increase Contrast, Reduce Motion) | The only glass is the system tab bar, which handles all three. Custom chips and cards are opaque `Palette` colours. Reduce Motion is covered everywhere. |
| Plyne's "when sessions usually land" | Completions store the day, not the time, so a reminder-window suggestion would need a core data change. |
| swiftui-autotest-skill | Covered by Apple's audit plus the large-text pass already done. |
| bonsai-ui haptics doc | BoldShift uses SwiftUI `sensoryFeedback` through `.haptic`, not UIKit generators, so its window-lookup issues don't apply. |
| Scrolling tabs video | No paging tabs in the app. |

# Eighth list (2026-12-15): Duolingo's behaviour, not its look

## Built

| Idea | Duolingo source | Result |
| --- | --- | --- |
| Practice on the path, not only in a tab | Path redesign (Stories and Tips on the path) | The step sheet has "Rehearse it with Pip first · 3 short parts. Nothing is recorded." It opens the matching rehearsal full screen (onboarding situation, else the path's). Its end offers "Go to today's step", which reopens the step, or "Back to Climb". |
| End on a win | Sessions end on an achievable beat | "Not today" now ends with a toast: "That's okay. Pip will be here when you're ready." (Rehearsals already end on "Rehearsal done… That counts.") |
| Mascot as emotional permission | Duo's voice in nudges | The reminder now reads "Pip is ready when you are · One small step, at your pace." Still nothing personal. The primer showed a front card ("Camp 1 is close · Three steps to go") that the app never sends; it now shows the real reminder word for word. |

Found while testing: a toast wider than the gap between the clock and the status icons sat under the status bar text. Wide toasts now drop below the status bar (two lines); short ones keep the island look.

## For later or for ChatGPT

| Idea | Note |
| --- | --- |
| A micro-win in onboarding (one private rehearsal before the reveal) | A real product change to the onboarding flow (mockups 8–10), worth a mockup first. |
| duolingo/halflife-regression | A model for *when* to resurface a revisit. A core decision, alongside swift-fsrs. |
| Vibecode's interaction rules | Checked: praise holds until dismissed (the completion card), and there are no dead buttons (the audit's tap areas). "No whole-screen fades" conflicts with onboarding's deliberate cross-fades, and "springs under 350 ms" conflicts with the trail camera (0.6 s) and glide (0.9 s), which are scene moves, not control feedback. Kept as they are. |
| DuoGetStarted idle cues | Pip already has a time-driven idle loop with seven moods; blinking would add motion to a calm screen. |

Left out, as the list itself says: streaks, hearts, leagues, guilt notifications.

# Ninth list (2026-12-15): whole-app references

Checked first: `ProgressStore.restoreBackup` writes the backup straight over the current file. There's a confirmation ("Export a copy first"), but no undo. Recorded in `HANDOFF.md` for ChatGPT (core).

## Built

| What | Idea from | Result |
| --- | --- | --- |
| Journal export as readable text | getyak/daypage (Markdown notes) | Journal › share button: every finished step with date, version, rating, mood and note, as Markdown-style text. Saved to Files it's named "BoldShift journal.txt"; sent to Notes or Mail it's plain text. It only leaves the phone through the share sheet. Checked on the simulator by saving it and reading the file. |
| One command for every check | daypage's `make doctor` | `Scripts/check.sh`: lint, lint tests, contrast, core tests and the app build; `--audit` adds the accessibility audit. `BOLDSHIFT_DESTINATION=id=<UDID>` when simulator names repeat. |

Found while testing: the journal grouped steps 57–60 under "Camp 9 · Your next step", but there are 8 camps. They're now "To the summit".

## For later

| Project | Note |
| --- | --- |
| pocket-garden SafeSpace, MeditationMindfulnessApp breathing | A short "steady yourself" beat before a step keeps coming up. It's content with a safety angle (skills practice, not therapy), so it needs a content decision and a mockup, not code from these. |
| DueIn, habitizer, the HIG Live Activities checklist | For the widget / Live Activity work: shared model files, an App Group JSON snapshot (read-only for the widget, per `BUILD_PLAN.md`), Pip without a container box in the island, and concentric margins. |
| reeve's alternate app icons | A calm reward (a golden Pip icon at the summit) fits the brand, but it needs icon art first. |
| Mindwtr undo on restore | Matches the restore gap above (core). |
| SwiftUINavigation | Deep links arrive with widgets and intents. Today there's one `TabView` plus one sheet enum per screen. |

## Skipped

| Project | Why |
| --- | --- |
| Practice search (MeditationMindfulnessApp) | Practice has 7 situations, so search isn't needed. |
| Widget video | Apple's documentation covers it; read it when the widget target starts. |

# Tenth list (2026-12-15): the step task flow, plus references

The flow review's claims, checked against the app:

| Claim | Reality |
| --- | --- |
| "A step goes straight from unstarted to completed"; suggests a "Trying it now" state | It already exists: "Start step" puts the step in progress, and Climb's card shows "I did it" and "Change or stop" when you come back, even after locking the phone. |
| Completion shows a rating, a journal box and a revisit toggle at once | The card shows three rating pills (optional), then "Add a note" and "Done" as separate buttons. Revisits appear only in the journal, never on completion. |
| Haptic and double-tap lock on "I did it" | Already: a success haptic on completion, and `AppModel`'s busy guard stops a second completion. |
| Choreograph the return: sheet → path → Pip hop → sparks | Already sequenced: the card closes, the walked line grows (`Motion.walk`) while the camera settles, and the sparks count rolls over. The next step opens tomorrow, so no tap can double-trigger it. |
| One version at a time instead of three stacked | Each version is one line under a selectable card with the suggestion marked. That's a deliberate choice (mockups 2 and 27); swapping copy in place would hide the alternatives. Kept. |
| Primary action in the same bottom slot | Already: the bottom card's trailing button, and the pinned primary button on sheets and in rehearsal. |

## Built

| What | Result |
| --- | --- |
| The line you practised, carried into the step | After "Rehearse it with Pip first", the opening line you chose ("Have you been here before?") appears at the top of the step sheet as "The line you practised". It's held in memory only and cleared when the step is done, so "Nothing is recorded" stays true. Checked on the simulator through the full loop. It's also the in-app half of the "your line before the moment" Live Activity idea. |

## References

| Project | Verdict |
| --- | --- |
| SwiftUIFlow, KVKFlowCoordinators, task-flow-ios | The step → rehearsal → step loop is two flags and `onDismiss`; a coordinator framework would be heavier than the problem. |
| StayFocused (widget / shared UI target split) | For the Live Activity work: keep Live Activity views in a shared folder compiled into both targets. |
| moodbound-free | Non-clinical language and a support sheet already match "Need more support?". Nothing to add. |
| swiftui-animation skill, SwiftAnimPlayground, PhaseAnimator video | `withAnimation(_:completionCriteria:_:)` is available if a sequence ever needs strict chaining. Today each beat has its own trigger. |

# Eleventh list (2026-12-15): becomio, content integrity, release prep

## Built

| What | Idea from | Result |
| --- | --- | --- |
| A content language lint | voiceover-mastery-ios (curriculum data checks) | The core already validates structure (60 steps a path, unique IDs, non-empty text, versions). `Scripts/content_lint.py` covers language for the curriculum review: 30 findings today. 22 "practice" used as a verb where the app writes "practise", 7 titles over 30 characters, and one "weakness" in a Pip's tip (speaking step 21). No clinical or streak words. Runs in `check.sh` as a report. |
| App Store screenshots in one command | app-store-screenshots | `Scripts/screenshots.sh <UDID>`: eight screens from the `-seed` states plus a new Debug-only `-tab` argument, with a 9:41 status bar override. Checked: all eight captured cleanly. |

## Ideas from becomio, checked against BoldShift

| Idea | Verdict |
| --- | --- |
| Personal start of day | Same as the 3 AM rollover question already open for ChatGPT (`DayPolicy`, core). |
| Log a step from the notification | Later, with the Live Activity: completing from a notification would skip the rating and note, and it needs the store in the background. |
| Reminders anchored to a routine ("after my first coffee") | **Built 2026-12-15.** You › Daily reminder has "Tie it to a routine · Optional" (40 characters). The reminder then reads "Pip is ready when you are · After my first coffee. One small step, at your pace." A live "Your reminder" preview and the primer show exactly that, and the screen says the words appear on the Lock Screen. Stored only on the phone and cleared by erase. Checked on the simulator, and the screen is in the accessibility audit (11 screens). |
| Guilt-free pauses | Not needed: there's no streak to protect. A break already means "Welcome back" and the gentle version. |
| Immutable history | Already: completions are append-only and validated. |

## Skipped

| Project | Why |
| --- | --- |
| GitHub Actions CI / TestFlight workflows | You've chosen manual CI (`[skip ci]`). Revisit when shipping. |
| iOSAgentSkills, widget-generator skill | Agent prompts; the widget work will follow Apple's documentation and this repo's rules. |

# Twelfth list (2026-12-15): start and finish flows

## Built

| What | Idea from | Result |
| --- | --- | --- |
| Confetti on finishing a step | ShipSwift confetti, ConfettiSwiftUI | Rewritten as one `Canvas` in a `TimelineView` (`ConfettiBurst`, about 100 lines, no dependency). Two cannons from the lower corners, drag, sway and paper flip, in the path's colours and Pip's sparkle shape. The clock stops when the burst ends, and Reduce Motion skips it. |
| Slide to start | Unlocker | `SlideToCommit`: the slide-to-unlock idea in our own track. It commits past 85 %, gives a medium haptic, and has an accessibility action, so VoiceOver users don't need to drag. |
| Photo as a memory | MediaPicker, camera-picker | Native `PhotosPicker` (no library permission needed) and a small `UIImagePickerController` wrapper for the camera. Only one photo per step. |
| Paged flow with a progress bar | PopupView, onboarding pagers | One full-screen cover with our `SegmentBar`, so no popup library is needed. |

## Not adopted as dependencies

| Project | Why |
| --- | --- |
| PopupView | A full-screen cover with pages covers it. Zero-dependency rule. |
| MediaPicker | Multi-select and albums are more than one photo needs; PhotosPicker is built in. |
| ConfettiSwiftUI | Its look (emoji and many shapes) reads as party; ours is a calm burst in brand colours. |

# Thirteenth list (2026-12-15): ritual over taps

## Built

| What | Idea from | Result |
| --- | --- | --- |
| Celebration matched to the rating | The "match the celebration to how it felt" note | Camp (every 7th step): 220 pieces, the camp name and the camp sound. "Too hard": no confetti, an encouraging Pip, a slow warm glow, a soft haptic, "That took real nerve". Gentle version: 50 pieces, "counts in full". Otherwise the normal burst. |
| "Look how far you've come" | The callback idea | At a camp, the success screen quotes their first written note ("Back on Step 2, you wrote: …"). |
| Polaroid memories | SnapJournal-Project (layout idea only) | `PolaroidPhoto`: white print, wider foot, slight tilt. In journal cards and a "Where you were brave" row in Growth that opens the entry. |
| Quiet sounds | Subsonic (API shape only) | `.sound(_:trigger:)` mirrors `.haptic`. Four tones are synthesised as WAVs in code, so there are no audio assets or licences. They use the ambient session, so they follow the silent switch. You › Sounds turns them off. |
| Distinct haptics per outcome | SwiftUIHapticFeedback | Success for bright and camp, a soft impact for "Too hard". |

## Already covered or not adopted

| Project | Why |
| --- | --- |
| HoldToClickButton | Slide to start already makes starting deliberate, and the app has a hold-to-confirm for erase. |
| GlassFan | A radial menu for three versions would hide them; the list shows all three at once. |
| SwiftUI-FlipView, MGFlipView | Good fit for flip-over camp medallions, which aren't built yet. A ~40-line `rotation3DEffect` card would do; next candidate. |
| photo-memory-journal | One photo per step needs no tags or flow layout. |
| Confetti_Effects | Same Canvas + TimelineView approach we already use. |
| Subsonic (as a package) | Zero-dependency rule; the code version is ~100 lines. |
| Altitude-based atmosphere | Already there: the landscape changes by camp. |

## December 29 hardening research

Checked public repository documentation instead of importing frameworks. No code or assets were copied; the production dependency count is unchanged.

| Reference | Decision in BoldShift |
| --- | --- |
| [Nuke](https://github.com/kean/Nuke) (MIT) | Use its general separation of image loading, decoding and cache ownership as inspiration. Implement a local bounded ImageIO decoder actor, cancellable view tasks, resolution-specific NSCache keys and lazy journal groups. No networking, prefetching framework, CDN or package. |
| [Swift Navigation](https://github.com/pointfreeco/swift-navigation) (MIT) | Its state-based navigation guidance reinforces the existing enum-driven sheets. Queue Climb requests while an editor or paywall is open; bind finish to the saved attempt. No new navigation architecture. |
| [Swift Clocks](https://github.com/pointfreeco/swift-clocks) (MIT) | Keep existing native Date/Calendar injection in pure domain tests; add deterministic home/local timezone and reminder-bank tests. No clock dependency or general scheduler. |
| [SnapshotTesting](https://github.com/pointfreeco/swift-snapshot-testing) | Retain XCUITest accessibility audits and screenshots for now. A test-only image comparison package would require a baseline approval flow and simulator verification. |

Do not pursue gamification frameworks, health scores, remote analytics, alternative StoreKit SDKs or new widget state stores. They would duplicate current features or compromise the local-first architecture.

## December 30: the learning brief

Nothing was added to the app or its tests: still no packages. The licences are the ones named in the brief; the sources weren't downloaded or copied, so there are no notices to carry.

| Project | Decision |
| --- | --- |
| swift-snapshot-testing (MIT), AccessibilitySnapshot (Apache-2.0) | Not added. `ScreenPictureTests` compares eight real screens with the simulator's own pictures in about 150 lines, and the audits already read every page the way VoiceOver does. |
| swift-custom-dump (MIT), swift-clocks (MIT) | Not added. Swift Testing says which line changed, and every date in the core is already passed in. |
| SwiftFormat | Not added. `design_lint.py` holds the rules that matter, and a reformat would bury the history. |
| FSRS and other memory models | Not used. Confidence isn't recall; "least practised, then longest ago" can be explained to the person. |
| SwiftInk (MIT) | Reference only, as before. The typed rehearsals already branch on the reply. |
| WhisperKit, whisper.cpp, MLX | Not needed. Apple's on-device recognition is enough for showing someone their own words. |
| RevenueCat, TelemetryDeck | Not used. StoreKit 2 is in place, and the app sends nothing. |
| xcstrings-tool (MIT), KSCrash (MIT), ZIPFoundation (MIT) | Later, if a second language, a crash that Xcode's organizer can't explain, or a too large backup ever asks for them. |
