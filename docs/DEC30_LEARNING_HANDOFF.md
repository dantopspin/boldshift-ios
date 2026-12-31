# December 30: learning handoff

What was done from the "BoldShift Claude implementation brief", what was already there, and what's left. Written for whoever picks this up next.

## Where it is

| | |
| --- | --- |
| Branch | `pip/new-style`, pushed to `integration/dec29-hardening` (pull request 7, draft). `main` is untouched at 25cac91 |
| Started from | f29a495 |
| Ends at | the commit that adds this file; see `git log f29a495..` |
| Save format | version 5 (was 4) |

## Already there, kept as it was

Three 60-step climbs from 360 exercises, 105 event steps, one ranking engine with a seed per person, typed rehearsals that branch on the reply, 18 "Prepare now" scenarios, setup that shows and keeps the first exercise, nerves answers that reset when the exercise or version changes, StoreKit 2 with a welcome offer, two copies of the save, backups, widget, Live Activity, dictation for the journal, design and content lints, contrast checks, and an accessibility audit of every page.

## New

| Area | What | Where |
| --- | --- | --- |
| Skills | 30 skills; each of the 465 exercises has one | `Content/content.json`, `Learning.swift` |
| Lessons | 42 one-minute lessons for the first week of each path; the chosen line waits on the step; the idea comes back on a later step | `LessonView.swift`, `StepFlow.swift` |
| Suggestions | Least practised skill first, then longest ago; the reason is shown; the choice names each skill | `Curriculum.pick`, `ClimbView.swift` |
| Result | Names the skill and the count; difficulty is asked only after a hard one | `StepFlow.swift` |
| Events again | All five kinds always offered; finished ones can be done again, one a day, no second award (Pro) | `RepeatEvent.swift`, `EventAdd.swift` |
| Growth | Skills in the last 30 days, for real and in private, and all of them since the start | `PracticeGrowth.swift` |
| Speaking | Optional, on the iPhone only, in rehearsals | `Dictation.swift` |
| Rehearsals | Six more scenarios (24) | `RehearsalLibrary.swift` |
| Setup | The version chosen before "Start later" is kept | `Journey.swift`, `OnboardingView.swift` |
| Checks | Content lint knows skills and lessons; a reviewed file of suggestions; eight screen pictures | `Scripts/`, `Tests/`, `ScreenPictureTests.swift` |

## Bugs found on the way, and fixed

- **The journal's microphone never showed, on any iPhone.** Its check for speech support was attached to a view that starts out empty, which SwiftUI never runs. The page checks now, and a test looks for the button. Dictation has therefore never been used by anyone: check it on a real iPhone.
- **VoiceOver couldn't reach a question opened from an event page** while the page hung on its row (found and fixed before it was committed).
- **The backup test sometimes failed.** The app was right: the mark leaves the disk at once, but macOS can answer from a cache. The test now reads the disk, and still fails when the app's fix is taken out.

## Saves, backups and going back

- Version 5 adds optional fields: chosen lines, repeat plans, earlier events and the version kept for a step. Versions 1 to 4 open as before, and backups from them restore.
- An older build refuses a version 5 save and says so; it doesn't change or erase it. Don't put an older build over this one on a tester's phone without a backup.
- Every new field is checked when a file is read: ids, dates, counts and order. Repeat plans can't add sparks, steps or camps.

## Dependencies

None added, in the app or in the tests. What was considered and why not: `docs/OPEN_SOURCE_REVIEW.md`, "December 30".

## Checked

On December 30, on a Mac and an iPhone 16 simulator with iOS 26.2.

| Check | Result |
| --- | --- |
| Core tests (`swift test`) | 187 pass |
| Design lint, its own tests, contrast | 0 problems, pass |
| Content lint, strict | 0 findings |
| Unsigned Release build (`Scripts/check_release.sh`) | Builds; the bundle check found no test files |
| App tests of every flow that changed | Pass, about 35 of the 103. Largest text, night, setup, steps, events, challenges, Growth, purchase |
| Screen pictures | 8 of 8 match. A picture altered by 2% fails the test |

- **Not run here:** the rest of the app tests, and iOS 18. The Mac was kept cool. GitHub hasn't finished the full set either: on f29a495 it was stopped by its 60-minute limit, now 150. Don't merge until that run has finished and passed.
- **Reduce Motion:** the new pages have their branch in code; they weren't watched with it on.
- **Two app tests needed a change, not the app:** after purchase tests, the simulator's store keeps its products, so closing the plans shows the welcome price. The tests now decline it.
- **One odd run:** the picture test once passed with an altered picture in place. It didn't happen again in five tries, the same pair of tests included, and the cause isn't known.

## Not measured

- Launch time, memory, battery and scrolling weren't measured in this round, so nothing is claimed. `Scripts/check_performance.sh` does it on a cool Mac.
- Whether any of this brings people back or sells Pro. The app sends no data; App Store Connect's own numbers after a launch are the only source.

## Only on a real iPhone

Speaking in a rehearsal and in the journal (permission, a call coming in, the lock screen), Face ID, camera, notifications, widgets and the Live Activity at midnight, purchase and restore in the sandbox. List: `docs/device-verification.md`.

## Before a release, in this order

1. **A person reads the words:** 465 exercises, 42 lessons and 24 rehearsals, for tone, safety and sense. All of them are drafts. Someone who works with social anxiety would be best.
2. App Store Connect: Monthly $14.99, Weekly $4.99, Lifetime $69.99, and `com.dantopspin.boldshift.pro.lifetime.welcome` at $49.99; the App Group; agreements and tax.
3. A public address for the privacy policy (`ProLinks.privacy` is empty) and a support email.
4. The real iPhone list above, with VoiceOver from start to finish.
5. TestFlight with a few people outside the team; see where they stop in the first week.
6. App Store pictures and text (`docs/APP_STORE.md` is older than this version).

## Waiting for the owner

- A yearly plan: the price and whether to have one. Nothing is built, because no product or price is agreed.
- Whether doing an event's steps again should stay part of Pro.

## Set aside

- Lessons after the first week, more words for days 15 to 60, a second language, a weekly look back.
