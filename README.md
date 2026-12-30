# BoldShift

**Confidence is a skill. Train it.**

BoldShift is a native iPhone app for building social confidence through small, real-world steps. Each path is a 60-step climb selected from a 120-exercise bank through eight camps to a summit, with one step a day, private rehearsals, and Pip, a small flame that grows with every step you take.

Native SwiftUI · iOS 18+ · Swift 6 · local-only data · no account

## The product

- **Three paths:** Social confidence, Public speaking and Assertiveness. You pick one in onboarding.
- **The climb:** 60 steps per path drawn from 360 everyday exercises, 8 camps (one every 7 steps) and a summit. Five event packs add 105 exercises: presentations, job interviews, networking, meetings and difficult conversations or negotiations. Setup starts with one of six first steps, a line said out loud with Pip. Every step has a gentle, a standard and an alternative version. The gentle version still counts.
- **No streak punishment:** there are no deadlines and no missed-day counts. A quiet "3 days in a row" appears from the second day and is simply absent after a gap. Pip stands for accumulated courage, not for a streak. After a break, Pip welcomes you back and suggests the gentle version.
- **Learning:** every exercise practises one of 30 skills. The first week of each path, and steps 8, 14 and 21, have a one-minute lesson with Pip for both of the day's exercises (60), and what you take from it waits on the step's page. Pip suggests a skill that's new, fits what you want to practise or has had less practice, and says why. Practice keeps the ideas you took with you.
- **Practice:** private rehearsals where Pip plays the other person. You choose replies, see how they might land, then try it for real. You can say it out loud and see your words, on iPhones that recognise speech by themselves. There are no scores and nothing is recorded.
- **Getting ready:** something coming up? One rehearsal now, free, or a little every day for a talk, an interview, a meeting, a hard conversation or meeting people (Pro): 7 or 14 days at your own pace, or the event's steps once more. It leaves the climb and sparks as they are.
- **Growth:** the skills you practised in the last 30 days, sparks, camps, a calendar of practice days, and a journal of notes and ratings, with optional "worth another try" revisits.
- **Pricing:** the first 7 steps of each path are free (to Camp 1), on two paths of your choice. The third path comes with Pro. BoldShift Pro unlocks every step on every path, as a monthly plan or a Lifetime purchase, with no trial. Prices come from StoreKit.
- **Privacy:** progress stays on the device in `Application Support/BoldShift/progress.json`, with an identical second copy (`progress-copy.json`) that opens if the first is damaged or missing. Both, and the photos, are part of the owner's iPhone backups. Backup and restore use a versioned JSON file including attached memory photos. Older backups remain readable. There's an optional Face ID / passcode lock, and erasing data requires a hold to confirm.
- **Not therapy:** the app teaches skills, and links to support resources ("Need more support?").

## Screens

| Area | What's there |
| --- | --- |
| Onboarding | Welcome; choose a path; Pip's reply; situation and time questions (each skippable); reveal of your climb |
| Climb | The trail scene, whose landscape changes by camp; today's task on one page with a small scene (slide to start, then one question); after it, one question, a spark lit by holding, and the result: easier, the same or harder than guessed, the skill they practised, an optional photo and note, and confetti at camps only; camp guide (tap the line under the title) and all 60 steps; Camp 1 reached; tomorrow's step to choose; one of their own on a sign by the trail; welcome back; summit |
| Practice | Suggested rehearsal, their own challenges (one waiting at a time is free) and a grid of situations; the rehearsal flow (choose a reply, feedback, private practice, done) |
| Growth | Stats, camps, calendar, "Where you were brave" photo prints, and journal |
| You | Pro, reminders, haptics and sounds, privacy lock, backup and restore, support, erase data |

Design mockups (36 boards): https://claude.ai/artifact/4naxrUX49Z6k5Nxh4ZATvE

## Project layout

```
BoldShift/                 App target (SwiftUI)
  BoldShiftApp.swift       App entry, AppModel, storage location, erase
  RootView.swift           Tabs, You, backup, loading and recovery screens
  OnboardingView.swift     Onboarding plus shared bubble and choice views
  ClimbView.swift          Trail scene, bottom cards, moments, summit
  StepFlow.swift           Start and finish flows, slide to start, confetti
  PracticeGrowth.swift     Practice, Growth, journal, note editor
  RehearsalView.swift      Rehearsal flow on RehearsalSession
  LessonView.swift         One-minute lessons, skill names
  RepeatEvent.swift        Getting ready: one rehearsal, or a little every day
  PurchaseManager.swift    StoreKit 2 and the Pro screen
  Reminders.swift          Daily reminder and its preview
  PrivacyLock.swift        Face ID / passcode lock
  Intents.swift            App Shortcuts (Open today's step)
  DesignSystem/            Palette, Typography, Metrics, Motion, Pip, components
Sources/BoldShiftCore/     Pure Swift domain: journey, progress store, rehearsal engine
Tests/                     Swift Testing suite for the core (swift test)
Content/content.json       Draft curriculum (needs review before release)
Scripts/                   Design lint, contrast and lint tests
Reference/Kavsoft/         Reference samples only (not compiled); README lists what was adopted
```

The app target compiles the same core sources that SwiftPM tests.

## Design system

Every screen uses the tokens in `BoldShift/DesignSystem`. `Scripts/design_lint.py` enforces them and must report 0 problems:

- Colours come from `Palette`, type from `Typography` (Bricolage display with role-based sizes), and radii and spacing from `Metrics`.
- Motion comes from `Motion` tokens. Every transition has a Reduce Motion branch.
- Haptics go through `.haptic`.
- Use Buttons, not tap gestures.
- No network calls anywhere, app or core: BoldShift is local-only (StoreKit, through Apple, is the one exception).
- Pip (`PipView`) has twelve moods, listed with their moments in DESIGN.md.

The full rules are in `DESIGN.md`. Icons are covered in `ICONS.md`.

## Development

Open `BoldShift.xcodeproj` and run the shared **BoldShift** scheme on an iPhone simulator (iOS 18+). Read `AGENTS.md` / `CLAUDE.md` before coding.

Before every commit, run `Scripts/check.sh` (add `--audit` for the accessibility audit). It runs:

```sh
swift test
python3 Scripts/design_lint.py
python3 Scripts/test_design_lint.py
python3 Scripts/test_contrast.py
python3 Scripts/content_lint.py --strict
xcodebuild -project BoldShift.xcodeproj -scheme BoldShift -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

For integration or release verification, run `sh Scripts/check_release.sh`. CI also builds the unsigned iPhoneOS Release product and verifies the embedded widget, required assets/fonts and licenses, exact curriculum, privacy declarations, permitted usage descriptions, and absence of common test/reference resources. This is not a signed archive or device test. Both CI jobs retain their existing automatic triggers on integration pushes, main pushes, and pull requests.

Accessibility: `BoldShiftUITests` runs Apple's accessibility audit on 11 screens (each opened with a `-seed` state), plus every page of the start and finish flows:

```sh
xcodebuild test -project BoldShift.xcodeproj -scheme BoldShift -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

New Swift files must be added to `BoldShift.xcodeproj/project.pbxproj` by hand: a file reference, a build file, a group entry and a sources-phase entry.

### Testing a moment (Debug builds only)

Launch with `-seed <state>` to open straight into a moment. The scheme lists them as disabled launch arguments (Edit Scheme › Run › Arguments). From the command line:

```sh
xcrun simctl launch booted com.dantopspin.boldshift -seed campLimit
```

| Seed | Opens on |
| --- | --- |
| `fresh` | Onboarding |
| `ready` | An ordinary day, 3 steps done |
| `campLimit` | Camp 1 reached, the free limit |
| `campEve` | Six steps done and a note on step 2: the next finish is the Camp 1 moment |
| `welcomeBack` | Back after a 10-day break |
| `forest`, `snow` | 24 and 45 steps done, to see the higher parts of the trail |
| `summit` | All 60 steps done |
| `again` | Public speaking's summit, with the interview steps under way again |
| `recovery` | The "couldn't open your climb" screen |

Seeds write to `Application Support/BoldShift-debug/` and never touch real progress. Release builds don't contain this code.

`-tab practice` (or `growth`, `you`) opens on that tab. `Scripts/screenshots.sh <UDID> [folder]` captures eight App Store screenshots from these states with a 9:41 status bar. Use an iPhone Pro Max simulator for the 6.9" size.

### Content checks

`Scripts/content_lint.py` reports pressure or streak words, clinical claims, the "practise" verb spelling, long titles, missing camp names, exercises without a skill and lessons that don't fit in `Content/content.json`, for the curriculum review. `--strict` fails on any finding.

### Snapshots

- `Tests/BoldShiftCoreTests/Fixtures/suggestions.txt` is what Pip picks for nine made-up people over 21 steps, and why. After a wanted change, read the difference and run `RECORD_SUGGESTIONS=1 swift test --filter suggestionsMatch`.
- `ScreenPictureTests` compares eight screens with reviewed pictures, for the simulators that have a folder in `BoldShiftUITests/ScreenPictures`. After a wanted change, look at it and run `sh Scripts/record_screens.sh <simulator id>`.

### Testing purchases

Running from Xcode uses `BoldShift/BoldShift.storekit`: Monthly $14.99 (auto-renewable), Lifetime $79.99, its launch price $59.99 and its welcome price $49.99 (all non-consumable), with no charge. The launch price shows there by default; add `-noLaunchPrice` for the regular price. Clear test purchases in Xcode › Debug › StoreKit › Manage Transactions. `simctl` launches don't load the file, so test the paywall from Xcode.

## Status

`HANDOFF.md` is the current state: what's built, what has been checked on the simulator, what hasn't, the product experience findings, and the Dynamic Island plan. `BUILD_PLAN.md` holds the approved decisions and release gates.

Release gates still open:

- independent curriculum review of both banks
- device verification of the new widget / Live Activity target
- StoreKit sandbox testing with a real sandbox account (local StoreKit testing works)
- device checks: dictation, Face ID, notifications
- a manual VoiceOver pass (reading order); the automated audit passes on 10 screens


### December 28 integration branch
Read `docs/DEC28_HANDOFF.md` for the current integration changes and checks. The existing 60-step journey remains intact; alternate exercises are selected from stable slots and all prior IDs are retained. The widget is a private shortcut; the Live Activity is an explicitly requested read-only Lock Screen cue, not a cross-process writer.
