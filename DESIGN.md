# BoldShift design guidelines

The single source of truth for how BoldShift looks, moves and reads. Every screen, component and asset follows this file. If something you need is not covered, add it here first, then build it.

Reference mockups: [BoldShift rebrand directions canvas](https://claude.ai/artifact/3CLeoLckmMVWq7o1qnsLVW), page "Trail + mascot", rows Q1–Q6 and Q7–Q11. Where a mockup and this file disagree, this file wins.

---

## 1. Brand

**What BoldShift is:** a flexible 60-stop real-world confidence training journey. The app is a journey you can see, not a to-do list.

**Personality:** warm, brave, a little playful, never childish. A coach who is on your side, not a drill sergeant and not a therapist.

**The three ideas everything comes back to:**

1. **The path is the product.** The user always sees where they are, how far they have come and what is next.
2. **Pip is accumulated courage, alive.** The mascot is progress made visible, never decoration.
3. **Calm light, bold moments.** Most of the screen is soft daylight. Colour and motion are saved for today, rewards and celebrations.

**Name:** always "BoldShift", one word, capital B and S. Never "Bold Shift", "BOLDSHIFT" or "Boldshift".

---

## 2. Platform

- Native SwiftUI, iOS 18 and later, iPhone only, portrait.
- **iOS 26+:** system Liquid Glass for the tab bar, sheets, toolbars and the view toggle.
- **iOS 18–25:** the same shapes with `.regularMaterial` / white at 94% opacity. Layout never changes between OS versions; only the material does.
- System chrome (navigation titles, alerts, share sheets, keyboards) stays native and uses SF. Our fonts are for our content.
- Light and dark, chosen by the phone. Every colour is a named token with a day and a night value (§28), so dark mode is a token change, never a layout change.

---

## 3. Colour

### 3.1 Core tokens

| Token | Light | Role | Rules |
|---|---|---|---|
| `ink` | `#14161C` | Primary text, icons | 18:1 on white |
| `inkSecondary` | `#4E5A6B` | Secondary text, captions, inactive tabs | 7:1 on white, 6.3:1 on `ground`. The lightest colour allowed for text. |
| `ground` | `#EEF4FC` | Screen background behind the scene | Never pure white |
| `card` | `#FFFFFF` | Cards, bars, chips, sheets, bubbles | |
| `cardMuted` | `#EEF2F8` | Quiet areas that aren't controls | |
| `control` | `#DAE2EE` | Secondary and disabled buttons, camp chips | At least 1.15 against `ground` and `card` |
| `track(for:)` | `#CFE3FB` / `#FCDDC4` / `#E4D3F8` | Slider groove and calendar arrows, by path | Text on it is `actionDeep` |
| `hairline` | `#DCE3EE` | Borders, unselected outlines | Never for text |
| `disabledMark` | `#A9B6C8` | Dotted future trail, inactive marks | Never for text (2:1) |

### 3.2 Path colours

Each path owns one hue. It means "you, your progress, act here". It is used for the walked trail, finished stops, the primary button, the active tab and the view toggle.

| Path | Fill (marks, shapes) | Action (text, buttons) | Tint (backgrounds) |
|---|---|---|---|
| Social Confidence | `#1A8CFF` | `#0A66CC` (5.6:1 with white) | `#EAF4FF` |
| Public Speaking | `#FA7918` | `#B4530C` (5.0:1) | `#FFF1E6` |
| Assertiveness | `#9B49E8` | `#7A28C9` (7.1:1) | `#F5EEFD` |

- **Fill** is never used behind white text: white on `#1A8CFF` is 3.4:1, which fails. Buttons and text always use the **Action** value.
- Only the current path's colour appears on screen. Other paths' colours appear only when choosing or switching a path.
- Code references `PathTheme.current.fill / .action / .tint`, never the hex.

### 3.3 Meaning colours (fixed, same on every path)

| Token | Fill | Text on light | Tint | Only for |
|---|---|---|---|---|
| `gold` | `#F5A623` | `#8A5A00` (5.9:1) | `#FFF4DE` | Today's stop, camps, rewards, XP, the summit, Pip |
| `ember` | `#FB5436` | `#B93A20` (5.7:1) | `#FFF1EC` | Errors and too-long warnings (text only) |
| `onGold` | `#2A1A00` | | | Text or icons placed on a `gold` fill (8.3:1) |

- Gold is earned. Never use it for decoration, headings or buttons that are not about a reward.
- Ember never means "error". Errors use system red through native alerts.

### 3.4 Scene palette (the world)

| Token | Day | Dusk (streak at risk) |
|---|---|---|
| `skyTop` / `skyBottom` | `#E3EEFC` / `#F5F9FE` | `#F1E6EF` / `#FBF3EE` |
| `sun` | `#FFE7B3` | `#FFD3A8` |
| `ridgeFar` | `#E6EDF8` | `#ECE4EF` |
| `ridgeMid` | `#DCE6F4` | `#E3DAEA` |
| `ridgeNear` | `#D2DFF0` | `#D9D0E5` |
| `slope` | `#C9D8EC` | `#CFC6DE` |
| `road` | `#FFFFFF` → `#EDF2F9` toward the horizon | same |
| `roadCurb` | `#AEBFD8` | same |
| `post` | `#B89B72`, gold cap | same |

- The scene is always lighter and less saturated than anything interactive on top of it. If a mark in the scene competes with a button, the scene is wrong.
- **Light comes from the sun, top right.** Faces turned toward it are lighter; faces turned away are darker. Every view follows this. (The Q6 map mockup has it backwards and must be fixed in the build.)

---

## 4. Typography

Two families, bundled in the app, both under the SIL Open Font License:

- **Bricolage Grotesque** (display): headlines, day numbers, prices, the wordmark. Weight 800 only.
- **Nunito Sans** (text): everything else. Weights 600, 700 and 800 only. Never 400, which is too thin on the light scene.

Every size is tied to a text style with `relativeTo:` so it scales with Dynamic Type. Sizes below are at the default size (Large).

| Token | Family | Size / weight | Tracking | Line height | Use |
|---|---|---|---|---|---|
| `display` | Bricolage | 34 / 800 | −1.0 | 1.05 | One per screen at most: paywall, onboarding, Pip sheet |
| `screenTitle` | Bricolage | 24–30 / 800 | −0.6 to −0.8 | 1.05–1.1 | Week title in the header, sheet headings |
| `cardTitle` | Bricolage | 19–20 / 800 | −0.3 | 1.1 | Challenge name in the today bar and cards |
| `numeral` | Bricolage | 16–22 / 800 | 0 | 1 | Ring numbers, prices, +XP badges |
| `body` | Nunito Sans | 15 / 600 | 0 | 1.4 | Paragraphs, descriptions |
| `bodyStrong` (`.label` in code) | Nunito Sans | 16 / 800 | 0 | 1.3 | Settings rows, row titles, plan names, stat pills |
| `button` | Nunito Sans | 15–17 / 800 | 0 | 1 | All buttons |
| `eyebrow` | Nunito Sans | 12 / 800, UPPERCASE | +0.4 to +0.6 | 1.2 | The line above a title: "TODAY · 2 MIN · +50 XP" |
| `caption` | Nunito Sans | 12–13 / 700 | 0 | 1.35 | Speech bubbles, legal lines, helper text |
| `label` | Nunito Sans | 11 / 700–800 | 0 | 1.2 | Scene chips, tab labels. The smallest text allowed. |

Rules:

- One `display` or `screenTitle` per screen. Hierarchy comes from size and weight, never from colour alone.
- Eyebrows use ` · ` (middle dot) between facts, and uppercase is only ever applied to eyebrows.
- Numbers that change (XP, streak, days) use `.contentTransition(.numericText())`.
- Text inside the scene (chips, labels) sits on a white chip, never straight on the sky or haze.
- Sentence case everywhere ("Start 3 free days", not "Start 3 Free Days"). The only exceptions are eyebrows and proper names.

---

## 5. Spacing, shape and layout

### 5.1 Grid and spacing

Every gap is a multiple of 4, named for the relationship between the two things (`Space` in `Metrics.swift`). Pick by relationship, never by eye: the closer it is, the smaller the gap. Mockup 44 shows it on a real screen.

| Token | pt | The two things are |
|---|---|---|
| `Space.tight` | 4 | One thought: a title and the line that explains it |
| `Space.close` | 8 | Parts of one control: chip next to chip, an icon and its label |
| `Space.beside` | 12 | Belongs to: a number beside its tip, a heading above its list, stacked buttons, options of one question |
| `Space.peer` | 20 | Same kind, next one: tip after tip, card after card |
| `Space.section` | 32 | A new subject |
| `Space.hero` | 48 | A new moment: around a celebration or a welcome |

Padding, from an edge to its content (`Inset`): `page` 20, `card` 20, `button` 16, `chip` 12, `row` 12.

- **Outside beats inside:** the gap around a group is always larger than any gap within it, at every level of nesting.
- **Headings lean down:** 12 to their own content, 32 from whatever came before.
- Sizes of drawn things (marks, tracks, Dynamic Island offsets) are `Metrics`, not spacing.
- `Scripts/design_lint.py` rejects raw numbers and token sums in `spacing:` and `.padding`.

### 5.2 Corner radii

| Token | Radius | Used on |
|---|---|---|
| `sheet` | 34 (top corners) | Bottom sheets |
| `card` | 24 | Today bar, banners, content cards |
| `chipCard` | 16 | Every option you choose between, tips, rows inside a sheet |
| `button` | 15 | Primary and secondary buttons |
| `bubble` | 16 | Pip's speech bubble |
| `chip` | 10–12 | Scene labels, small tags |
| `pill` | full | Stat pills, view toggle, tab bar, progress ring |

Nested shapes are concentric: inner radius = outer radius − padding.

### 5.3 The journey screen (Trail and Map)

The scene fills the whole screen, edge to edge, under the status bar. Everything else floats on it, in this fixed order from top to bottom:

| Layer | Position | Height |
|---|---|---|
| Header row: path title | top safe area + 10 | 40 |
| Title row: week title, day line, view toggle | below header, 6 pt gap | 44 |
| Optional banner (at risk, announcements) | below title row, 10 pt gap | content |
| **Scene focus zone:** today's stop and Pip | middle third of the screen | — |
| Today bar | 12 pt above the tab bar | 76 |
| Floating tab bar | 26 pt above the bottom edge | 64 |

Guardrails:

- **Pip and today's stop are never covered**, not by a card, banner, bubble or chip. If something must grow (Dynamic Type, a long translation), the camera moves the scene up; the stop never slides under a card.
- **One primary action per screen.** On the journey it is the today bar's button.
- At most **four scene chips** at once (next day, the day after, the camp, the summit). More than that turns the world into a form.
- Speech bubbles sit beside Pip, never above the header and never over a chip. Maximum about 40 characters.
- Every tap target is at least 44 × 44 pt, including toggle segments and chips that open a day.
- At accessibility text sizes (AX1 and up) the today bar can grow to two rows, scene chips hide, and the day list stays available to VoiceOver (see section 12).

### 5.4 Shared patterns

One of each, all in `DesignSystem/`. The design lint rejects one-off values.

| Pattern | Tokens | Rule |
|---|---|---|
| Depth | `.elevation(.rest / .raised / .floating)`, `.cardSurface()` | Cards rest. Round buttons, scene labels and prints are raised. Things over other content float. |
| Pip | `PipSize.mini 40, small 56, medium 96, large 144, hero 208` | Beside a tip, beside a card title, leading a prompt, leading a page, the finish. Only the world scene and the poster scale their own. |
| Outlines | `Stroke.hairline 1, outline 1.5, selected 2` | A quiet edge, a choice not chosen, the chosen one. |
| Choices | `.choiceSurface(_:path:)`, `.chipSurface(_:path:)` | Chosen: path tint, 2 pt line, tick. A chip in a row: solid path colour. |
| Close | `CloseButton` | 44 pt, white, raised. The dark one is only for a control on top of a photo. |

**How a page opens** follows what it is for:

- **To decide:** a sheet from below (step page, camp guide, add a note, plans).
- **To do:** full screen without tabs (a step in progress, every rehearsal, the summit).
- **To read:** a push with Back (journal, poster, situation library).

---

## 6. The world

### 6.1 Trail view (default)

- First person: the road runs from the bottom of the screen toward the summit on the horizon.
- The road narrows with distance, with a curb (side face) and trail posts that shrink as they recede.
- The walked stretch nearest the camera carries a solid path-colour centre line and a 7% path-colour tint. Ahead, the centre line is a dotted `disabledMark`.
- Haze sits between ridge layers. Further away means lighter and lower contrast.

### 6.2 Map view

- From above, isometric: the whole 60-day climb as one mountain with switchbacks.
- The current week shows every day. Other weeks show only their camp, with the week's name.
- Same stop states, same colours, same Pip (smaller).
- The today bar shows overall progress ("4 of 60") and "Go to Day N", which returns to the Trail view.

### 6.3 The view toggle

- Two segments, Trail and Map, in one pill on the right of the title row. The active segment is filled with the path's Action colour and has a white icon.
- Icon-only, so each segment has an accessibility label ("Trail view", "Map view") and the selected one is marked as selected.
- Switching is a camera move, not a new screen: the camera tilts up and pulls back (Trail → Map) or swoops down (Map → Trail), and Pip is matched between the two.
- The app remembers the last view per user.

### 6.4 Stops

| State | Look |
|---|---|
| Done | Path-colour platform, darker side face, white check |
| Today | Gold platform, lighter top rim, pulsing gold glow, Pip on it |
| Ahead | White platform, `hairline` outline, day number in `inkSecondary` |
| Camp (day 7, 14, 21…) | Gold-tint platform with a tent and flag |
| Summit (day 60) | Gold flag with a soft pulse, always visible on the horizon |
| Locked by the paywall | Same as Ahead plus a small lock. Never greyed into invisibility. |

Platforms are ellipses with a side face of 6–12 pt, scaled by distance. Never flat circles, never Duolingo-style coins.

---

## 7. Pip

- **Pip is a spark: accumulated courage, alive.** There is exactly one Pip on any screen (friends appear as small gold sparks with their initial, never as a second Pip), and Pip only appears where progress is shown (journey, completion, paywall, streak screens, onboarding).
- **Drawing:** a flat yellow flame (`#FFCF3D`) with a loose, slightly uneven slate outline (`#39435F`), big white eyes with moving pupils, and orange shoes. No gradient or shading. At night only, a soft gold glow sits behind it (§28). Pupils and mouths stay near-black (`#1B2440`). Pip never takes the path colour.
- **Character:** nervous, but goes anyway. Pip feels what the user feels, and never mocks, scolds or sulks.
- **Source:** the poses live in `Scripts/draw_pip.py`, which writes `PipPoses.swift`. Never edit that file by hand. Colours are `PipInk`, each one `Palette` token.
- **Small sizes:** under 76 pt only the face, under 48 pt only dots and a smile. On the trail Pip keeps its whole body (`part: .whole`). Tinted system surfaces use the one-colour shape.
- **Size on the Climb follows permanent completed stops**, growing gently (18% by step 60), so its raised hand stays clear of the bubble.
- **Poses and when to use them:**

| Mood | When |
|---|---|
| Happy (also welcoming, encouraging; tilted for curious and listening) | Everyday, today's stop, returning after a break, practice |
| Nervous | Before something hard: the plan, "What worries you most?", "How nervous are you?" |
| Determined | While a step is under way; under the thumb on the slider |
| Celebrating | Something was finished, reaching a camp, hopping to another trail |
| Relieved | Asking how it felt, and after a step harder than guessed. Never cheer a hard moment |
| Resting | Until tomorrow's step |
| Hiding (behind the curtain) | "What's coming up?" only, when an event is added from You |
| Speaking (at the microphone) | Saying the line only |

- Pip's voice in bubbles is short, first person, encouraging, never guilt-tripping: "6 days. Still lit!", not "Don't let me die!".

### Launch

- `LaunchScreen.storyboard` shows the logo's own scene close up: Pip in the corner, looking up at the name, with the sun by day and the moon by night (boards 140-141). `LaunchScene` draws the same picture in the app from the same four images, then Pip stretches up toward the name once and stays up while the picture fades (board 259). Change both together.
- The sky fills the screen. The hills and Pip are full width and pinned to the bottom, so Pip is never cut on a shorter iPhone.
- On a fresh start the picture stays for `Motion.launchHold` (1.2 s), so it never blinks. The app loads meanwhile; that time isn't added to it. Coming back from another app never waits. Reduce Motion: no stretch, and 0.8 s.
- The pictures come from `python3 Scripts/render_launch_art.py` (needs Chrome). Sky and hills are 2x only, to keep them light to unpack.
- The app icon is finished art from the owner, not drawn by the script: `AppIcon.png` (sun) for light and `AppIcon-Dark.png` (moon) for dark. iOS makes the tinted version.

---

## 8. Motion

Same philosophy as Money App: every animation has a job, nothing waits on decoration, and everything respects Reduce Motion.

### 8.1 Tokens

| Token | Spring | Use |
|---|---|---|
| `press` | 0.15 s, no bounce | Button and tile press-in (scale 0.97) |
| `snappy` | 0.22 s, no bounce | Toggles, selection, numbers updating |
| `smooth` | 0.30 s, no bounce | Chips and banners appearing or leaving |
| `camera` | 0.60 s, no bounce | Trail ↔ Map switch, moving the camera to the next stop |
| `hop` | 0.45 s, bounce 0.15 | Pip hopping between stops |
| `celebrate` | 0.50 s, bounce 0.15 | Completion card, +XP badge, camp reached |

Screens name the moment, not the spring: `Motion.choose(reduceMotion)` picks an option, `Motion.change(reduceMotion)` moves to the next page or state, `Motion.finish(reduceMotion)` marks something done. With Reduce Motion all three are the same 0.2 s fade. Movement that follows a finger or a measured height stops instead of fading.

- Never ease-in. Never iOS's default 0.5 s `withAnimation {}`. Never a raw `.spring(...)` in a view; use the tokens.
- Animate transform and opacity only. Never animate the size of the whole scene or relayout lists.

### 8.2 Ambient loops (the world feels alive)

| Loop | Period | Amplitude |
|---|---|---|
| Pip flicker | 1.4 s | Scale 0.97 ↔ 1.05, anchored at the base |
| Today glow pulse | 2.2 s | Opacity 0.5 ↔ 0.85, scale 1 ↔ 1.08 |
| Pip idle hop | Every 2.6 s | 5 pt up |
| Sparks rising | 2.4 s, staggered | 26 pt up, fading out |

At most one subtle ambient loop on screen at once. Idle hops and sparks are off by default. They pause when the app is in the background or the screen is not visible.

### 8.3 Key sequences

1. **Day complete:** platform flips to path colour with a check (`snappy`) → +XP badge pops (`celebrate`) → the streak number ticks up → Pip hops along a dotted arc to the next stop (`hop`) → the camera follows (`camera`) → the completion card rises (`celebrate`). Total under 1.6 s, and tapping skips to the end.
2. **Camp reached (every 7th day):** the above, then one confetti burst (64 pieces, 2.2 s) and Pip cheering. Once per camp, never repeated on revisit. Every other day gets eight small gold sparks and no confetti; the summit gets sixteen. None of it plays with Reduce Motion or Low Power Mode.
3. **Nothing at risk:** the scene never darkens and Pip never looks sad because a day was missed.

### 8.4 Reduce Motion

| Normal | With Reduce Motion |
|---|---|
| Camera moves | Cross-fade, 0.2 s |
| Pip hops | Pip appears at the new stop |
| Ambient loops | Off. Pip holds the matching static pose. |
| Confetti | A static "Camp reached" badge |

### 8.5 Haptics

Haptics go through one modifier that respects the user's setting.

| Moment | Token | Haptic |
|---|---|---|
| Any button press | `.press` | Light impact |
| Picking an option | `.choose` | Selection |
| Holding or sliding to confirm | `.commit` | Medium impact |
| Something finished | `.finish` | Success |
| Finished, and it felt too hard | `.finishSoftly` | Soft impact |
| Changing page | none | Silent |
| A break | none | None. We don't punish. |

---

## 9. Components

Each component exists once in code and is reused everywhere. No one-off copies.

| Component | Spec |
|---|---|
| **Header** | Wordmark (Bricolage 22/800) on the left; nothing else lives in the header. XP appears when it is earned (completion) and on the profile, never as a permanent counter. |
| **Days in a row** | Quiet caption beside the sparks chip, under the sparks on the success page and in Growth's stats: "3 days in a row". When some of those days had no step, Growth adds "with what you did off the climb". See 21.4 |
| **View toggle** | Pill, 3 pt inner padding, segments 40 × 32 (hit area 44), radius full. Glass on iOS 26+. |
| **Today bar** | `card`, radius 24, padding 12. Contents: progress ring (52); eyebrow + `cardTitle` + the "Gentle version · 30 s" text button (path Action colour, 12/800, underlined, 44 pt hit area); primary button. On Map the middle column shows overall progress and the button reads "Go to Day N". |
| **Progress ring** | 52 pt, path-colour arc on `#E6ECF4`, numeral + "of N" in the centre |
| **Primary button** | Path Action colour, white `button` text, radius 15, height 48–54, 4 pt solid bottom shadow in a darker shade (the "step"). One per screen. |
| **Secondary button** | `control` fill, `ink` text, same shape, no step shadow |
| **Scene chip** | White at 94%, radius 10, padding 4 × 8, `label` 11/700–800, shadow `0 2 8 rgba(20,22,28,0.06)` |
| **Speech bubble** | `card`, radius 16, padding 9 × 11, `caption` 13/700, tail pointing at Pip |
| **Banner** | `card`, radius 20, padding 12 × 14, 40 pt icon disc in the meaning colour's tint, title `bodyStrong` + one line of `caption` |
| **Plan option** | A choice (§5.4) with a filled check when selected and an empty circle when not. |
| **Sheet** | System sheet with detents; top radius 34 on iOS 18–25 fallback; grabber; `CloseButton` |
| **Tab bar** | Floating pill, inset 18, height 64, four tabs: Climb, Practice, Growth, You. System glass on iOS 26+. |

Shadows: the three elevations in §5.4, nothing else.

---

## 10. Flows and surfaces

### 10.1 Gentle version

- Every challenge has a gentle version: the same skill, smaller (about 30 seconds, lower stakes). It is offered on the today bar, never hidden in a menu.
- Doing the gentle version counts in full for the day and earns half the XP. The stop has the same completed check, and the journal notes the variant. Offer a safe alternative or defer without penalty.
- Never frame it as failure. Copy: "Gentle version · 30 s", never "Easy mode" or "Skip".

### 10.1a How Pip suggests

Suggestions come only from what the user said or did, always say why in one line, and never lock a choice. First match wins (`PathProgress.suggestion`):

| Signal | Suggested version |
|---|---|
| Back after a break | Gentle |
| Last step felt very nerve-racking, with no rating | Gentle |
| A rated step among the last three felt too hard, and none since felt better | Gentle |
| Daily time is 2 minutes | Gentle |
| Last two steps were both private and felt just right or too easy | Gentle, the small real-life step |
| Last step was private | Private |
| Last two steps both felt too easy | Standard |
| Last two steps were gentle and felt just right or too easy | Standard |
| Last step was gentle | Gentle |
| None of these | Standard, with no message |

- Daily time has two answers, 2 minutes and 5 minutes or more, because only those change what Pip suggests.
- "Start gently" after a break opens the step's page with the gentle version chosen; it never starts a step unseen. While a step is under way, "What to do" opens the same page, where it can also be stopped.
- Every step has two exercises. They're always different kinds (`scene`), such as one with people and one by message, or one out loud and one just noticing. "Show me the other exercise" switches between them until the step is started; the choice is saved with the profile.
- The rehearsal offered on the step page and in Practice shares the step's subject (`RehearsalLibrary.situation(for:)`). Once today's step is done, Practice goes back to the situation chosen in onboarding.
- Steps rated too hard can be tried again in private from Practice. This never changes progress.

### 10.2 Completing a day

- Completion is one tap, persisted idempotently before any celebration (Live Activity completion is postponed), then the celebration sequence (section 8.3), then the completion card.
- The card asks **"How challenging was it?"** with optional responses (Too easy, Just right, Too hard). Mood is a separate optional journal field and an optional voice note (up to 30 seconds, transcribed on device). No minimum text, no required field.
- Optional photo and a written note live in the journal entry, not in the completion card.

### 10.3 Show a friend (boards 242–244)

- Offered at each camp and at the summit: in the corner of the flag page and of the look back, and quietly on Climb's card. Never on the win itself (10.9), and not on the first day, which is only about tomorrow. At the summit it's the quiet button under "Keep practising". Also in You, "Show a friend", at any time.
- `ShareMomentView`: the picture, one choice ("Just the number" or "With a step I did"), "Your notes, feelings and photos are never on it.", and Share. The number is chosen from the start.
- `ShareMoment` holds a count and a step's title. The page is never given the profile, so nothing private can reach the picture.
- The picture is an export: always light, always the same text size, 9:16. It goes with one line of text and, once `ShareLinks.appStore` is filled in, the app's address.

### 10.4 Widgets, Live Activity and reminder (board 52)

- **Widgets (board 124):** `WidgetCard`, shared with the app. Medium: a big Pip on the left, words on the right. Small: Pip above the words. Three states: the shortcut everyone sees first ("One small step", "Open your climb"), waiting ("Ready when you are" and the sparks), and done (warm background, Pip asleep, "Done for today"). Sparks are opt-in. After midnight the done state ends by itself. Light or dark with the phone (§28). Lock Screen widgets, round and wide, never show progress. Where iOS tints widgets, Pip is one solid shape with the face cut out (`PipArt(silhouette:)`). Signed App Group provisioning is required.
- **Live Activity:** only when someone keeps a step on the Lock Screen, never with app lock on. Shows Pip, the exercise's title and "I did it" / "See the step" on `Palette.ink`. Both are links into the app: "I did it" opens the finishing page and saves nothing by itself. Dynamic Island compact: Pip and "Step 12".
- **Daily reminder:** one a day at a chosen time, quiet on days a step is done. iOS holds 14 one-off reminders (`ReminderPlan`), renewed each time the app opens, so they stop after two weeks away. Buttons: "Open my step" and "In an hour". Never contains progress. On the day after a step it names the next one, once ("The one you picked" or "Pip picked one for you", then "Today: ask where something is."); on every other day the words are general (`NamedStep`, boards 195-198). "Name my step" in You turns this off, and app lock always does.
- **Offer (board 51):** once, after the first spark and after tomorrow's step is picked (or after one of the next two steps, if that visit ended first), with four times to pick from. The sheet shows the real reminder before iOS asks. iOS asks for permission only after a time is picked. Not offered if a reminder is set or notifications are off.
- Links: `boldshift://climb`, `boldshift://step`, `boldshift://finish`, `boldshift://with?step=12` (a friend's invitation, 10.6). They only open pages, wait for anything on screen to close, and expire after two minutes.

### 10.5 Onboarding

Section 24: one goal, whether there's a date, then the first step itself. The climb is shown after the first spark. Reminders are offered once, on the climb, before any system permission.

### 10.6 Do this one with me (boards 245–249)

- On the card for tomorrow, once the step is picked: "Do it with a friend". `AskFriendView` writes the message, they can change it, and Apple's share sheet sends it. "Nothing else is sent."
- An invitation (`StepInvite`) is a link with the exercise's number in it: no name, no progress. Until `ShareLinks.site` is filled in, only the words are sent. A step from an event's climb can't be shared: it belongs to that person's day.
- **A friend who's new** starts on the step itself (`FriendStepView`), before any question. "I'm in" goes to the first session of the same kind; the shared step then waits beside their climb as "With your friend" (§31). "Show me something easier" is the normal setup. iOS doesn't pass a link through the App Store, so after installing they tap the message again.
- **A friend who already climbs** gets the same page. The step goes beside their climb, or is simply today's step when it's the same one. It never uses up their own free challenge. One friend's step at a time is free; while one waits, the page says so and opens that one.
- **Afterwards:** the result page of that step says "You asked a friend along", and "Tell my friend" is the main button. A friend's step ends the same way for the one who was invited: "Your friend asked you along", and "Tell my friend". For the one who asked, only for the step they asked about, and only until they've told them or gone back to the climb. The app remembers one step's number, in the file of §41.
- Never: rankings, a friend's step count, a reward for inviting, a reminder to invite, or the contacts list. Climbing together, with each other's sparks in view, needs a server and a new privacy promise; it's left until after launch.

### 10.7 Rehearse with Pip

- Before a challenge, the user can practise it out loud: Pip plays the other person, the user holds to talk, and Pip gives up to three short notes (what went well first, then one thing to try).
- Begin with scripted branching rehearsal and typed input. Speech must explicitly require supported on-device processing; otherwise use typed input. Only label verified processing as on-device. Recordings are not stored unless the user saves them to the journal.
- Notes are encouraging and specific ("Try it without 'sorry'"), never scores or grades.
- The way out is always "I'm ready for the real thing", which returns to the challenge.

### 10.8 Support

- A quiet "Need more support?" link appears in onboarding (under the questions) and in You → Help. It opens a sheet with local crisis lines and a short note that BoldShift is practice, not therapy.
- Never use it as a nudge, and never place it next to the paywall.

---

### 10.9 Borrowed patterns (from the Duolingo review, adapted)

Interaction patterns we use, in BoldShift's own look and tone. Mockups 20–27 on the [final screens canvas](https://claude.ai/artifact/4naxrUX49Z6k5Nxh4ZATvE).

- **Speaking is optional and explained first.** Before the first spoken part, a card says why the microphone is needed and that speech stays on the iPhone; only then the system prompt. Every spoken part offers "Can't talk out loud right now", which switches to a silent or typed version with no penalty.
- **Feedback slides up.** Rehearsal feedback is a gold sheet from the bottom: Pip, "How it might land", one or two sentences, an optional "Why this can work", then "Try another" and "Continue". No green/red, no "correct/incorrect", no sounds that signal failure.
- **Sparks fly clear of Pip.** `SparkBurst.reach` sets how far they go; at 1 they stay behind a Pip of the same size.
- **Questions before losing something** use `.alert`, never `.confirmationDialog`: on iOS 26 and later that one hides the cancel button.
- **Nothing old comes back.** Closing the finishing page closes that day's completion card first, so it never shows behind the page.
- **First spark, once (boards 122, 123).** After the very first completed step the finishing page itself asks: "Light your first spark". Holding the button for 0.9 s fills the ring; Pip lights up, the sparks fly and the count goes to 1. That is the celebration, so there is no second page, no Share and no stats. A short touch gets a hint; a second one lights it anyway, and so does VoiceOver. Later steps use the normal success page.
- **Widget question, once (board 125).** On opening the app with the small or medium widget on the Home Screen and at least one spark: "Show your sparks on the widget?", with the real widget as the preview. Never with app lock on, never in the same visit as the reminder question, never while a step is under way. Afterwards it lives in You.
- **Camp guide.** The map's camp banner opens a guide sheet: what the camp practises, three tips, "Got it".

Not borrowed, on purpose: hearts or lives, combo counters, gems, shops, daily quests, chests, leaderboards, timed events, streak goals with rewards, App Tracking Transparency, "How did you hear about us?", and plan choices during onboarding.

## 11. Copy and voice

- Second person, present tense, short: "Two minutes where people can see you."
- Encourage, never shame. "Still time: 2 min" instead of "You're about to fail".
- No medical or therapy claims ("cure", "treat", "anxiety disorder"). Say "build confidence", "practise", "step outside your comfort zone".
- Buttons start with a verb and say what happens: "Start 3 free days", "Climb", "Plant it".
- Digits for numbers ("6 days", "+50 XP"). Prices exactly as StoreKit returns them.
- No emoji in the UI. Pip carries the emotion.
- The dismissible paywall shows localized StoreKit prices and renewal terms, Restore, Terms and Privacy. Never gate earned progress, journal or export.
- No trial initially. If offered later, reminders are optional and based on verified expiry. Practice reminders are deduplicated; private preview text by default.
- Onboarding states once, plainly: "BoldShift helps you practise confidence. It isn't therapy."

---

## 12. Accessibility

- All text meets 4.5:1 against what it actually sits on, including scene chips. Check with the tokens in section 3, not by eye.
- Dynamic Type up to AX5. Layout grows; text is never truncated in buttons.
- **VoiceOver:** the scene is one element with a summary label ("Day 4 of 60. Days 1 to 3 done. Today: Visible Waiting."), plus a rotor or list of days so every stop can be reached without seeing it.
- App lock covers the app in a window of its own and keeps what was open. It asks for Face ID once per opening; after a cancel, Unlock is there.
- A page with an unsaved note or photo asks before it closes.
- Colour is never the only signal: done stops have a check, locked stops have a lock, today has Pip.
- Increase Contrast: the scene haze is removed, and chips and cards get a 1 pt `inkSecondary` border.

---

## 13. Do's and don'ts

### Do

- Use tokens for every colour, font, radius, spacing value, shadow and animation.
- Keep Pip and today's stop visible on every journey state.
- Use the path's **Action** colour for buttons and text, and its **Fill** colour for marks.
- Use gold only for today, rewards, camps, the summit and Pip.
- Put scene text on a white chip.
- Give every icon-only button an accessibility label.
- Give every animation a Reduce Motion version.
- Draw the world with soft light from the top right, haze in the distance, and depth on every platform.
- Keep one primary button per screen.
- Write copy that is short, kind and specific.
- Offer the gentle version wherever a challenge is offered.
- Let a day be completed in one tap; everything after it is optional.
- Keep sharing to progress only.

### Don't

- Don't use raw hex values, `Color.blue`, `.font(.system(size:))` or `.spring()` in views.
- Don't put white text on a path **Fill** colour (`#1A8CFF` fails contrast).
- Don't use gold or ember as decoration, or ember for errors.
- Don't show more than one Pip, or Pip in the path colour.
- Don't draw stops as flat coins or circles in a zig-zag column. That's Duolingo's language, not ours.
- Don't use gradients on cards, buttons or text. Gradients belong only to the sky, the sun, the road surface, Pip's body and glows.
- Don't use emoji, ALL-CAPS titles or exclamation marks in more than one place per screen.
- Don't cover the scene with full-width opaque panels on the journey (sheets excepted).
- Don't add a third view mode, a fifth tab, or a fifth scene chip without updating this file.
- Don't let ambient motion run during a sheet, the keyboard or when Reduce Motion is on.
- Don't guilt-trip, nag or use dark patterns on the paywall (no fake timers, no hidden close button).
- Don't show XP or level as permanent counters in the header.
- Don't require typing to finish a day.
- Don't rank users against each other, anywhere.
- Don't grade rehearsals with scores.

---

## 14. How this is enforced

- All tokens live in `DesignSystem/` (`Palette`, `PathTheme`, `Typography`, `Metrics`, `Motion`, `Haptics`), the same way Money App does it.
- A lint script (`Scripts/design_lint.py`, ported from Money App) fails the build on raw colours, raw fonts, raw animations, raw haptics, tap gestures instead of Buttons, and icon-only buttons without a label.
- Contrast pairs from section 3 are covered by unit tests.
- Every pull request that touches UI includes screenshots for the default size, AX3 and Reduce Motion.
- Changing a rule means changing this file in the same pull request.

## 15. Revised product behavior

Follow BUILD_PLAN.md for approved release decisions. A climb is 60 completed stops at the user's pace, not a deadline. No destructive path switching or forced catch-up. Practice provides short scripted rehearsal, situational preparation and custom exercises. Growth contains journal, badges, camp posters and voluntary self-assessments, never inferred psychological scores. You holds independent saved paths, privacy, accessibility, export and reset. Rehearsal and speech, widgets and friend sync remain subject to the release gates. Prefer native tab bars and sheets. Keep personal data accessible after expiry.

## System surfaces (December revival)
The widget uses native system typography and adaptive system backgrounds; Pip is the app's own drawing, shared through `PipArt` and `Palette`. It is a generic, privacy-safe shortcut, never a second progress writer. Live Activities use the native system configuration, show only the public curriculum title after explicit opt-in, and route into the app. They never expose journal notes, rehearsed lines, ratings or path data on the Lock Screen. No new permission is requested automatically. Today's task is section 30. The optional Lock Screen cue is set and removed from "What to do" while a step is under way. A loading memory photo can be cancelled, and never blocks finishing a step. All existing typography, palettes and motion tokens remain the source of truth.

## 16. Growth accuracy
- The selected path's stats use total steps, completed camps and steps in the last seven saved-calendar days; the last figure is a rolling observation, never a streak target. The latest journal preview matches the selected path; All entries still opens the cross-path journal.
- The progress bar starts truly empty and marks the eight camp boundaries at 7, 14, …, 56 out of 60 (summit at 60). Calendar month/day labels and journal export dates use the profile's saved Gregorian timezone, even while travelling.

## 17. Purchase states
- Show checking access while the initial entitlement scan is unresolved, rather than a false locked state or premature upsell. Lapsed subscribers retain their earned steps and personal journal; the first-camp message only applies at exactly seven steps.
- Show Lifetime, then Monthly (section 26), allow partial catalog reload, show StoreKit's actual localized prices, and omit unsupported value comparisons. Prevent plan switching during a pending operation. Restore, Manage and Terms stay reachable with 44 pt minimum height and stack at accessibility text sizes.
- Plans page: section 26.
- Buying turns the page into a thank-you that leads to the next step (board 50). Opening plans while Pro is active shows the status page with Restore and Manage.
- Pro comes up only where someone reaches for it (board 53): the camp guide from camp 2, the card after the free steps, and You. It never opens by itself. The full card shows on the day it first appears, then becomes one line. Don't promise that a step "opens tomorrow" when it needs Pro.

## 18. Growth weekly recap and calendar accessibility
- Keep the recap inside the existing progress card. Summarize only the last seven saved-calendar days for the selected path, including today. Count actual completed versions and explicitly supplied difficulty ratings; no inferred skill score, target, comparison, or missed-day judgment. Show version mix when a non-standard version was used and rating mix only when at least one rating exists. Unrated and historical steps never become invented feedback.
- The month grid remains at standard text sizes. At accessibility sizes, show a readable chronological list of practised dates plus today (when in the current month), preserving month navigation and an honest empty state. This intentional layout change avoids capping Dynamic Type to squeeze seven columns; the grid is read-only and carries no actions lost by the list. Keep all date text at contrast-compliant tokens, identify both today and practised in VoiceOver, and never label empty dates failures.
- Use accessible text for the recap and calendar, with existing card, spacing and type tokens. No separate dashboard, new dependency, tracking or persistence.

## 19. Climb at accessibility text sizes
- Standard text sizes keep the edge-to-edge trail exactly as before. At AX1–AX5, replace the fixed-height scene/card stack with a vertically scrolling, branded journey summary using the same current-step card and existing All steps list. Pip is static and reflects earned progress; the native step actions and camp guide remain available. The nonessential visual coach overlay does not interrupt this layout.
- Shared scrolling titles scale and wrap rather than capping text. The Climb card stacks controls at accessibility sizes and the start ritual offers an equivalent native Start step button rather than requiring a drag. Both use the same save-before-transition action; no new progress or purchase behavior.

## 20. Interaction craft and native presentations
- One shared press-feedback implementation covers the existing plain branded, primary and secondary styles: 97% transform on touch down, brisk no-bounce release; 95% opacity (no transform) with Reduce Motion. The action itself remains a native button release. Disabled filled controls use the existing muted palette, never scale or emit a press haptic. Haptics continue through the single preference-aware modifier.
- Start/finish pages use the same short opacity transition in both directions, matching onboarding and avoiding false spatial direction or a second sheet-like transition. Native navigation and presentation transitions remain native. No layout-wide artificial motion.
- Slide to start follows actual global-coordinate translation and resets on short, reversed or cancelled drags. The strict 85% physical release threshold is retained, and holding at the very end starts too; projection never starts an exercise. VoiceOver/AX start still activates the same durable action. Toasts may instead dismiss from a deliberate upward drag/flick, settle without bounce and pause timeout while dragged. AX notices wrap and remain longer; VoiceOver can dismiss them.
- Use the native sheet presentation surface and detents on every supported iOS version. Pre-iOS 26 sheet corners remain the token radius, not a fake inset card or UIKit private view lookup. Compact decision trays fit measured content and scroll on overflow; AX sizes use the large detent. The brand palette and content are unchanged.
- Pip's idle movement plays one full cycle (28.6 s, where both rhythms return to zero) and then rests, so an open Climb screen costs no processor time. It plays again when the screen comes back.
- Ambient Pip motion is opt-in only for the uncovered visible welcome or selected Climb tab. Idle pauses when the app is inactive, Low Power Mode or Reduce Motion is on, a covering sheet/coach tip is open, or the surface disappears. Other Pip poses are static by default. Earned completion celebrations are separate, unchanged.

## 21. Proof, brave moments and memories (boards 54–62)

The reward is "I was nervous, I did it, and it went better than I feared", in the person's own answers and words.

### 21.1 Before and after

- One optional question before a step ("How nervous are you?": Calm, A little, Quite, Very) and the same one after, with the earlier answer marked "Your guess". Either can be skipped. `NervesScale`, `Nerves`.
- The guess is asked right after starting, saved with the attempt, and can't change afterwards (`recordGuess`). A step is compared only when both answers exist.
- The result says "Easier than you guessed", "Just as you guessed" or "You did it anyway" (harder). Harder is never a failure.
- Growth shows the last seven comparisons with a headline that says only what the numbers say. It is not a score, an average or a measure of anxiety, and it never uses clinical words.
- "Very nervous" with no rating makes Pip suggest the gentle version next, like "Too hard", unless the last version was private practice. Private stays private after difficulty or a break; two consecutive positively rated private steps can suggest a small real-life step (never the full one). An unfinished explicitly selected version takes precedence, and every supported version remains available.
- Rehearsal suggestions match the ready step, then an upcoming event on the current path, then a compatible situation preference or path default. A locked or completed-today step cannot be offered as today's hand-off. Onboarding offers compatible situations for the chosen path, while all remain available in Practice.
- Finishing a private revisit sets a seven-day suggestion cooldown in the existing local display preferences. Explicit hides and longer remaining suppression are respected. Earned history remains manually accessible, no answer or rehearsal log is saved, and no extra award is granted.

### 21.2 Brave moments

- Courage outside the 60 steps: a kind, a line, or both. Each adds one spark to the chosen path. It never moves the climb along, and it is free.
- Offered on Climb once the day's step is closed, and always in Growth. Each can be removed, and its spark goes with it.

### 21.3 The trail that remembers

- The walked line ends under the bottom card. It never runs behind the tab bar, whose glass would light it up.
- The "Next" label ends where the next platform begins; it never covers it.
- One count everywhere: Climb shows the sparks of its path, You shows the sparks of all paths. Both count steps and brave moments.
- The sparks chip opens the list of steps; a finished step opens its photo, words and comparison (`StepMemoryView`).
- A reached camp can have a flag with up to 40 characters. Suggestions are whole sentences from the person's notes on the way to that camp, never reworded. It is offered once when the camp is reached, if there is something to suggest, and stays available in the camp's guide.

### 21.4 Days in a row

- A small line of text from the second day, counting any step on any path and any brave moment.
- Today not being done yet doesn't end it. After a gap it is absent: no message, no zero, no "lost", no best-ever record, no freeze, no reminder about it and nothing to buy.
- No flame, badge or colour of its own, and never larger than a caption.

## 22. Flow rules (December 29 review)

- **Say it once.** The task's page has the title and nothing it doesn't need. The instruction, tip and rehearsal are behind "How to do it"; the versions behind "Make it easier".
- **First launch asks it too.** "How nervous are you?" is on the page that starts step 1, so the first finished step can already show a comparison.
- **One loud link.** In a list, only the newest entry asks for something in the path colour.
- **A choice looks like a choice.** Rows that change something in place show a tick, never an arrow. Arrows mean another page.
- **Every button shows its shape.** Secondary buttons use one fill, `control`, on the page and on cards. `test_controls_stand_out` fails if a control's fill fades into either.
- Growth opens on this week; the month is one tap away. Journal filters appear from five entries.
- You ends with About: privacy policy, terms and version. The policy text lives in `PrivacyPolicyView` and `docs/PRIVACY_POLICY.md`; change both together.

## 23. Switching paths (boards 76–78, 134–135)

Tapping another path asks first (`PathSwitchTray`): the step they'd be on, what stays saved, "Switch path" in the new path's colour and "Stay here". Nothing changes until they agree, and the trip starts once the sheet has closed.

After "Switch path" the row lights up, then the app goes to that path's trail. The page slides off to the right and Pip hops from the profile picture to today's platform (`TrailTravel`, `Motion.hop`). On landing he says "A new climb. Let's start small." or "Welcome back. Last time: …". A tap skips the move. VoiceOver hears which path is on.

- **Two paths are free, the third comes with Pro** (`Profile.access(to:entitled:)`). A path counts from its first finished step, so correcting a choice before that costs nothing. Moving between the two is always free.
- The tray says it before it happens: "This is your free second path. The third comes with Pro." A locked path shows a small lock on You, and its tray says what stays free, with "See plans" and "Stay here".
- When Pro ends with all three begun, nothing is lost. The path they're on stays, and the next one they switch to is the second they keep, said first.
- An event whose steps are on a locked path can still be counted down for free.
- Reduce Motion and accessibility text sizes: the page only fades.
- `TrailTravel` times the move, never the view: switching tabs can rebuild the view and cancel its work.
- `-slowTravel 8` (debug) slows the move so tests can act during it.

## 24. One thing per screen

A screen in a flow asks one question or asks for one action, never both. At most four answers, plus a quiet way out. A question that shapes a plan (all of setup, and adding an event) waits for **Continue**: grey until something is picked, and the pick can be changed first (`AskPage.next`, boards 260-261). The quick questions around a step and in a lesson move on by themselves after `Motion.answerPause`. Back is always there. Continue stays put, so Pip shrinks and then leaves until every answer and the quiet way out fit above it. No typing unless the person chooses it. Everything already known is filled in or left out.

### First launch (boards 203–227)

The person says one line out loud with Pip and lights a spark before the app explains itself. About two minutes.

| Page | What's on it | What moves on |
|---|---|---|
| Welcome | What happens now, and three promises | "Get started" |
| Goal | "What would you like to get easier?" and six situations | Pick one, then "Continue". "I'm not sure yet" goes straight on with a conversation |
| Date | "Is there a talk coming up?" | Yes: `EventSetupView`. No: the first idea. Calls skip this page: they have no climb of their own |
| Lesson | The three pages of section 33 | "Take this line with me", or "Skip to the step" |
| Say it | The scene, the step, their line, "Make it easier" | "I said it", or a quiet "Later" |
| Felt, spark, result | Section 30, from the same view (`FinishStepFlow`) | "See my climb" |
| The climb | "Your climb is ready" (`ClimbReadyView`) | "Go to my climb" |

- **Six first steps** (`firstSteps` in `content.json`, `FirstStep`), one for each situation. Each belongs to a path, so nobody chooses a path in setup. Each names the exercises for days 2 and 3, and the reason shown for day 2. Those two are suggested, so nobody chooses between two; the other exercise stays on the step's page.
- **Three ways to say it:** out loud, in a whisper, in their head or signed. Each counts in full, and the result says only what they did.
- **Later** saves the step, its line and its version. They wait on the climb with no spark and no reminder question.
- **One write:** setup and the finished step are saved together before the spark is shown (`AppModel.finishFirstSession`). A line becomes theirs when they take it or say it; skipping the lesson and choosing Later records none.
- How much time they have a day is asked in You, not here.

### First launch with an event

A situation with its own climb in `content.json` (`eventClimbs`) goes to `EventSetupView`: when, what worries you, the climb, a guess, say it, how it felt, the win. Each page is an `AskPage`: Pip and the question above, `AnswerList` in reach of the thumb, a quiet way out below. "Continue" goes on once something is picked; "Skip" and "Later, or not sure" go on by themselves. `ComingUp` asks the situation when an event is added later.

The climb is built in the core (`EventClimb.plan`): one step a day for the days left, the opening line first, the full run-through last to be dropped. Its steps take the next places on the path, so sparks, history, the free limit and backups follow the same rules. The setup and the first win are saved together, before the win is shown. Its spark lights by itself: the guess and the line already asked enough. Event steps carry the words to say (`SayCard`).

**Your climb is ready** (`ClimbReadyView`) is the same page with and without an event: the trail, and one card with the title, the facts and the button. Each fact has a small picture from the climb (`ClimbPicture`), never a tick: most of them haven't happened yet.

- Each fact is something the app really did with an answer, or what's free. One with nothing true to say is left out.
- Facts settle in 0.28 s apart (`Motion.factPause`). The buttons work from the start, and the card never changes size.
- With VoiceOver, Reduce Motion or accessibility text sizes all the facts are there at once. At those sizes the page scrolls, without the trail.

## 25. You, as a profile (boards 130–132)

- `ProfileCard`: picture, name, since when, "What I'm climbing for", then sparks, camps (or steps to Camp 1) and days in a row. Days show from two on; a missed day is never pointed out.
- Nothing is asked during setup. Until something is added there is Pip's face, "Hello there" and one button.
- `ProfileEditor`: picture, name (40 characters), goal (60). All optional, saved together. Stored as `Person` in the progress file; the picture is cropped to a square and kept beside step photos, so backup, restore and erase cover it. A replaced picture is deleted.
- Name and picture never appear on widgets, the Lock Screen, posters or notifications.
- You has one sheet, held as an enum. Pickers join the page on the first tap: attached from the start they stop a fitted sheet from growing.

## 26. Plans page (boards 126–128, 254–258, 283–289)

- `PlansTrail` shows their own place on the climb: path colour walked, gold ahead. It gives up height before the prices leave the screen. On a 4.7-inch iPhone the small label and one line go too.
- One heading, up to three lines with small pictures from the climb (`ClimbPicture`: summit, tent, journal, flag, calendar, pencil, signpost), then the plans, then one pinned button with its terms under it.
- **The plans (boards 283-289, owner).** Monthly and Weekly side by side (stacked from extra-extra-large text), Lifetime as one line below: "Or pay once: Lifetime". Monthly is chosen until they pick; Weekly never is by itself. Each card says who it's for: "For the whole climb", "For one big moment". At accessibility sizes Lifetime is a card like the others.
- **"Save 50%"** on Monthly compares it with paying weekly for a month (52 weeks over 12 months). It comes from the App Store's prices, rounded down (`PlansComparison.monthlySaving`), and is left out under 5% or when the currencies differ.
- **Their goal first (board 254).** Opened from You, or before Camp 1, the heading is the goal they picked in onboarding (`plansHeading`). Without one it stays general.
- **The next step by name (board 255).** From Camp 1 to the summit, the climb page leads with a gold card: "Next: Step 8" and its real title, then the steps left. Before that it names the next camp (`PlansFacts`) and what stays free. Nerves and difficulty answers belong to Growth and practice recommendations, not sales copy.
- A tick means chosen or done, so it never marks a line about what comes next. The chosen plan keeps its tick.
- **The button says what happens:** "Subscribe for $14.99 a month", "Subscribe for $6.99 a week" or "Get Lifetime for $99.99". Under a subscription: the renewal, how to stop it, and that their steps and journal stay. Under Lifetime: "Pay once. Nothing to cancel."
- **Lifetime while subscribed (board 287).** A subscriber's Pro page offers "Pay once instead". Buying Lifetime doesn't stop a subscription, so the thank-you says which plan still renews and opens Apple's page to turn it off (`PurchaseManager.renewing`). The Pro page keeps saying it until it's off.
- A plan card holds the name, the price and who it's for. Terms live under the button.
- No yearly plan, trial, invented reviews or "most popular".
- No prices: say so, "Nothing was charged", and one "Try again".
- **Opened from something (boards 182-184).** The words reflect the explicit entry (`PlansReason`): earned climb progress, browsing plans, the personal challenge still waiting, a third path, dated event steps or a flexible 7/14-practice-day program. A flexible program has no deadline; earned practices remain in Growth. The plans, prices and button never change.
- **The welcome price (boards 186, 187).** Once the free camp is earned on any path (and before the summit), closing the plans may bring one small sheet with Lifetime at the welcome price, wherever they were opened (owner, 30 December 2026). After it they are back where they started. Three times at most, never twice in a day, never on a day a step felt very hard or harder than guessed, never on the day of their event, never while a purchase waits for approval (`WelcomeOffer`). The third says it's the last, and it is. No countdown. Both prices come from the App Store, and it only shows when the welcome price is really lower. "No thanks" is always in reach.
- **A quiet week (board 185).** For seven days after closing the plans, the card at the end of the free steps shows what's free first, with one link to the plans, and Pip says "I'm here either way."

## 27. The top edge (board 133)

`clippedBelowStatusBar()` fades scrolled content over `Metrics.topFade` below the safe area, on every iPhone. At rest nothing fades.

## 28. Night (boards 136-141)

- The phone decides. No setting in You, and no view asks which mode it is in unless the drawing itself changes.
- `Palette.color(day, night:)` gives a token both values. One value means it is the same day and night (gold, Pip, white on buttons).
- Dark is the logo's navy: `ground` `#0F1B2A`, `card` `#1B2B3F`. Never black or neutral grey. Lists set `listRowBackground(Palette.card)`, because Apple's rows are grey.
- `Palette.action(for:)` is a button or switch fill, under white. `Palette.accent(for:)` is path-coloured words, icons and lines. They match by day; at night `accent` is lighter so it can be read.
- Cards get a thin `cardEdge` at night, where a shadow can't show.
- On the trail the sun becomes the moon in the same place, with a few still stars (`NightSky`). Nothing twinkles.
- When a tall card lifts the trail, sky settles over the moon and snow behind the title.
- Pip keeps its colours and dark outline, with a soft gold glow behind.
- **Widget (board 142):** a dark sky with a few still stars above the words, or warm brown fading to navy once the day is done. Pip glows (`PipGlow`, shared with the app). The app's preview is the same view. iOS adds its own light along the top of a dark widget; don't correct for it.
- Lines beside Pip (the sleeping z's, speed lines, the floor) are `pipAir`, light at night, because they sit on the page and not on Pip.
- Always light: the shared camp poster. Always dark: the Live Activity.
- `Scripts/test_contrast.py` checks both modes; `testMainPagesAtNight` audits the four tabs.

## 29. Counting down to the day (boards 145-154)

Until a real event is over it names the Climb on its own path: "Your presentation", with the days left as the quiet line under it. The countdown stays small and grey; it informs, it never presses.

- **The line opens one small sheet** (`EventSheet`): the days left as stones with a flag on the day, "Change the date", and a quiet "It's not happening", which asks first. While it does, the camp guide is reached from All steps, "Camps".
- **Moving it** says what changes before it's saved: "10 days to go. 5 more small steps." If the new plan goes past the free steps, "The first 7 steps are free." is said there too.
- **The rules are in the core** (`EventClimb.swift`). Finished steps stay finished, a step already begun stays next, and the rest are chosen again for the days left. Days without a step shorten the plan by themselves; the full run-through is the last to go. Nothing says a day was missed.
- **On the day** the card asks for the opening line, once, out loud (`OpeningLineView`). It isn't a step: nothing is counted or saved, and it's free. Afterwards the ordinary step is there for whoever wants it.
- **The day after** asks "How did it go?" by itself once. The line under the title keeps the question for a week, then the Climb takes its everyday title back when no preparation remains. If steps are still pending, keep the quiet question so the user can move or close the event; never auto-present it after the first week. "It was moved" goes to the calendar.
- At the two largest text sizes the title stops growing, because "presentation" would break in the middle.
- **Added later, from You or Practice** (`AddEventView`, boards 150-154): one row, "Something coming up?", and one flow behind it: what it is, when, how to get ready (section 40), what worries you, and the plan. All five kinds are always there; one whose steps are done offers them again (section 34). Nothing is saved or switched before the last button. The plan names its path, what stays saved and how many steps are free.
- **The calendar for a new date** (boards 290-291) always reaches 14 days ahead, in three rows. Past days and the days after that are `disabledMark` and can't be picked. At accessibility sizes it is a list of those 15 days. Changing a date keeps four whole weeks. The rule is `EventDays`, in the core.
- **Without free steps** the same plan says its steps come with Pro. "Just count down the days" is free and keeps them on the path they're on; the day itself and the question after it then show on any path.
- Buying from that plan leads back to it (`ProView.backTitle`), now open, instead of on to another step.
- A second presentation offers only the steps they haven't done. With none left, the same steps can be done again (section 34); the days and the opening line stay free.
- "Use another line" on the day is for that page only.
- Debug seeds: `event`, `interview`, `eventDay`, `eventAfter`, `speakingLimit`.

### Reliability and accessibility refinements

- Both first-presentation nerves questions have a quiet Skip action. With either answer absent, the saved first win says "You did it." without inventing a comparison.
- A custom opening line is limited to 140 extended grapheme clusters and 600 UTF-8 bytes after trimming. Keep oversized text visible with a short instruction and disable Use this line until it fits; never cut a grapheme or enter an empty rehearsal.
- A private or Lock Screen widget uses the generic shortcut state for words, Pip pose and backdrop together. Optional progress is never fetched for an accessory family.
- Optional sound cues use the ambient session, respect the silent switch and the user's sound preference throughout onboarding and the app. They are silent during recording and when inactive; the first uncached cue can be silent rather than arriving late. No animation or interaction waits on audio preparation.

## 30. Today's task (boards 161-169)

One question or one action a page. Every step, every day.

| Page | What's on it | What moves on |
|---|---|---|
| The task | A small scene, the title, two links, at most one gold card | Slide to start (a "Start step" button at accessibility sizes) |
| The guess | "How nervous are you?" and four answers | One tap, or Skip |
| The climb | Pip runs in: "Here we go!", and the card says "Doing it now" | "I did it" |
| How it felt | The same four answers, with "Your guess" marked | One tap, or Skip |
| The spark | "Light today's spark" and one line about what they did | Holding for 0.9 s |
| The result | Sparks, a headline, the spark sliding from guess to result, the skill they practised | "Back to my climb" |

- **Scenes** (`TaskSceneView`): five kinds of step, each with one thing beside Pip. Noticing and talking: a bench under a tree. Asking: a market stall. Speaking: a microphone. Saying no: a pile of boxes. The kind is `scene` in `content.json`, and `content_lint.py` checks it. The land is the climb's own: hills, forest, then snow. A step's second exercise (`Curriculum.isSecond`) has a place of its own: flowers, a café table, a help point, a lectern, a door. Calls and messages, for their own challenges, show a phone. A presentation's steps show the microphone, meeting people the bench, and an interview, a meeting or a hard conversation the café table. Always decoration, hidden from VoiceOver.
- **Titles are plain actions** in 30 characters or fewer: a verb first, what to do, no jargon. "Ask where something is", not "Ask a Practical Question".
- **One card at most:** the words to say, or the line they practised, or the step's lesson, or an idea from an earlier lesson (section 33), or one true thing from their own answers (`PathProgress.encouragement`). With nothing true to say there is no card.
- "What I'm climbing for" from You joins the small line above the title, if they wrote one.
- **The slider is a piece of the trail:** stones light under the thumb and the page steps back. It commits past 85% on release, or as soon as the thumb reaches the very end.
- **Starting is saved at the end of the slide, finishing at the answer.** Closing the app on any later page loses nothing. The guess, the rating and a memory are added to what's already saved.
- **The spark** is lit by holding, with taps that get firmer. A second short touch lights it too, and so does VoiceOver's activate. On the first step ever the words are about the first spark.
- **The first spark says what's theirs** (board 216): "Your first spark is lit", what they did, the skill with "First time", their line under "Yours to use", and tomorrow's step by name. The same when the first step is done later from the climb. Very nervous: "You did it anyway".
- **The look back (board 181).** After step 7, "See how far you've come" shows day 1 beside today. How nervous each one felt shows only when today was calmer (`LookBack.calmer`); otherwise the two titles stand alone. No price on it: "See what's next" opens the plans, "Back to my climb" doesn't. **The order is the result, the flag, the look back, then the plans:** nothing is for sale before the celebration is over, and nothing waits behind the plans.
- **Not every result is a party.** Harder than guessed, or very nervous: nothing flies, Pip is relieved and the glow is warm. Confetti is for camps only.
- "Add a photo or note" opens from the result and has its own Save. Leaving with something unsaved asks first.
- Reduce Motion: pages fade, Pip doesn't run or grow, the spark appears at the result, and nothing flies.

- **A gentle or private version says so** above the title, with its own instruction under it, so nobody has to open a tray to see what they're about to do. "Other versions" changes it.

## 31. Their own challenges (boards 170-174)

Something they keep putting off, done the way a step is done.

- **Adding one:** "What do you keep putting off?" has four kinds and "Something else". The kind gives the verb and the scene; they type only the end of the sentence, up to 40 characters.
- **Doing one:** the task page, slide, guess, spark and result of section 30, from the same views (`TaskPage`, `NervesQuestion`, `FinishStepFlow`). There are no versions, no rating and no photo. A call, a question and a no can be rehearsed first.
- **Started isn't finished** (`StartedPage`, the same for the day's step). After the guess, one page says "Now it's your turn", names it and says "Come back and tell Pip when it's done." It waits for a tap ("Okay, I'm going", or "I already did it"). In the list, the one under way carries its own "I did it", and "Add a challenge" turns quiet.
- **The headline is what they did:** "You called the landlord". For "Something else" it's "You did it".
- **A friend's step** (`friendStepID`) is kept in the same place but never called theirs: "With your friend" on its page, tray and list, "Together" on the sign. Its page says what to do, as a step's page does.
- **One spark, on the climb they're on when it's done.** It counts for days in a row. It never moves the 60 steps, their dates or their awards.
- **Waiting:** a small wooden sign beside the trail (`OwnSign`), with no date, count or reminder. The one under way shows first, otherwise the oldest. It stands on the right under Pip's bubble, and on the left once the day's step is done. At accessibility sizes it's a card under today's step.
- **One waiting at a time is free, any number with Pro** (`Profile.canAddChallenge`). What's already there can always be opened, done or removed, also after Pro ends.
- Added from Practice, where it's the card right under Pip's suggestion, from tomorrow's card, and from "Add another one" on the result.
- Exercises typed into older versions open here as "Something else". The ones already ticked off keep no spark.
- Debug seed: `own`.

## 32. Tomorrow's step (boards 175-177)

- Days 2 and 3 after a first step from setup are suggested, so the card goes straight to that step, with the reason it follows.
- After any other step the card asks "Which one tomorrow?" and shows the step's two exercises as two places, without Pip. One tap settles it (`pickNextExercise`). If they leave it, the step stays the one it would have been, and nothing asks again.
- Then the card shows that step and **one true reason** from their own answers (`Curriculum.reason`): first about the same kind of step, then the skill Pip picked it for ("Something new to practise: Asking a question."), otherwise the line the task page would show. Each choice names its skill in one small line. With nothing true to say there's no reason.
- The next day Pip says "You picked this one." until the step starts.
- An event's steps are planned, so there's no choice; the card goes straight to the step.
- Below it, two quiet links: a brave moment, and one of their own when none is waiting. On the first day none of this shows, nor "Do it with a friend": the card is only about tomorrow.

### The first day goes on (boards 262-264)

The line said in setup is step 1. Someone who has just arrived shouldn't have to wait until tomorrow to try the app, so on that day only:

- **Step 2 is open.** Pip asks "Ready for one more?", with "Start step 2" and "That's enough for today". It's a real step with its spark. After it, or from day two, it's one step a day again.
- "That's enough for today" brings the card for tomorrow, with a quiet "Do it today after all".
- **With an event** the plan has one step for each day, so Pip offers a rehearsal instead, once.
- The questions about reminders and the widget wait until the day is done.
- The rule is `Profile.hasOneMore`: the first step was today, no other path has begun, and no event is planned on this one. A second step already begun can always be finished. `PathProgress` allows two steps on one day only for the first two.

## 33. Learning one skill at a time (boards 188-194)

Every exercise practises one of 30 skills (`Skill`, `skill` in `content.json`). The first seven steps and steps 8, 14 and 21 of each path have a lesson for both of the day's exercises: 60 in all.

- **The way in is one white card** on the step's page: "Learn it with Pip first". Slide to start still works at once; nobody has to learn before doing.
- **Three pages, one thing each** (`LessonView`): the idea; three ways to try it with Pip; Pip's answer and why it works. Tapping a line answers at once. No choice is better than another, nothing is scored, and Pip sometimes says no, kindly. "Skip to the step" and the close button lead back at any time.
- **"Take this with me"** puts their choice on the step's page in gold: "Your line" for words to say, "Your plan" for something to do. It can be changed until the step is done.
- **It comes back once it fits.** A later step on the same skill shows that lesson's idea with "You practised this on step 6". Only ideas they took with them come back.
- **The result names the skill** and how many times it has been, in place of the difficulty question; "First time" on the first step. After a harder one there's a quiet "This one was too hard", which makes Pip suggest the gentle version next time, but not on the first step ever. The rating itself stays on the Climb's card.
- **Picking the next step** (`Curriculum.pick`): of the step's two exercises, the skill they've practised least, then the one practised longest ago; the seed settles a tie. Only finished steps count, so the pick never changes while it waits. Their own choice always wins.
- Reduce Motion: the pages fade and Pip answers at once.

## 34. An event's steps again

For the next interview, or life after the summit. Only when the climb has no steps left for that kind of event.

- Planned from the same row, with the same three questions. The plan says "The steps you know, once more" and that the climb and sparks stay as they are.
- **Off the climb:** no spark, no camp, no place among the 60. They count for days in a row and for skills. One a day, one plan at a time, and a plan ends by itself after its day.
- **The page is the task page** with the instruction on it. "Slide when it's done", then "Done for today". Stopping is a quiet link and asks once.
- They look and work like every other plan for getting ready: the same row, page and list of past ones (section 40).
- **Pro.** After Pro ends the steps say so, what was done stays, and stopping is always possible.
- What the row opens hangs on the page, never on the row (`eventCover`): VoiceOver can't reach what's presented from inside a combined element.
- Debug seed: `again`.

## 35. Skills in Growth

- One card, "Skills · last 30 days", on every path together: how the steps were practised (section 37) and the three most practised skills. "All skills" lists every skill since the start with its last day.
- The 30 days before are named only after 60 days, so two whole months are compared. No arrow, no percentage, no colour for more or less.
- A month without steps says "Nothing new to name here. Everything you've practised is kept."

## 36. Saying it out loud

- On a rehearsal's own-words part, "Start speaking" shows their words as they say them (`SpeakAloudCard`). Up to a minute, then "Say it again" or "Clear my words". Nothing about how they said it.
- Speech runs on the iPhone only, and the microphone is asked for on the first tap. The words are in memory until the part, the rehearsal or the app is left.
- Without on-device speech the card isn't there. "I tried it" never depends on it.
- The page checks for speech (`Dictation.checkAvailable`), not the card: a view that starts out empty never runs its own `.task`. Debug argument for looking at it on a simulator: `-speechCard`.

## 37. Honest skill practice and later learning checkpoints

- Growth's recent skill breakdown says how many steps were **with people**, **in private**, **to prepare** and **other**, according to authored exercise context. Never say that a person actually spoke to someone based solely on a selected difficulty version. Event preparation (including repeat plans) is not evidence that the event happened.
- When Pip suggests a step: explain whether it introduces a new skill, fits their chosen situation, balances practice coverage or returns to a skill from an earlier step. The choice remains theirs. An explicit pick, a started or deferred step, and the first exercise preview never change under a new ranking rule.
- The same three-page lesson and optional Skip action return at steps 8, 14 and 21. No new navigation or rewards, no extra gate, and no duplicate teaching engine. Lessons are drafts until the content release review.
- If a repeat step becomes unavailable, offer a plain exit and a way to stop the plan without losing earlier work; never present a blank full-screen page.

## 38. Your lesson ideas

"More to practise" has an optional **Your lesson ideas** row once there is a finished lesson with a valid chosen response. It opens a native list across paths, newest completion first. At most one idea is featured under **Worth another look** after two civil days; prefer the active path when possible and rotate by day. All other earned ideas remain reachable, even on their completion day. No reminders, urgency, score, locked access or new records.

A review shows the original teaching idea and prompt first, then offers **See my earlier choice** to reveal the previous choice and its explanation. Choices are not answers to a test: choosing differently in real life is fine. Nothing changes XP, camp progress, difficulty, entitlements or history. The UI returns through native navigation. Verify default, AX3, AX5 and VoiceOver on device before release.

## 39. Richer rehearsals

- The six situation groups keep their existing order, with six scenarios in each group: one familiar default rehearsal and five curated scenarios. Twelve additional scenarios cover closing a conversation, quiet moments, recovering a turn, asking for help, callbacks, written details, a shorter talk, technical problems, time to decide, changed plans and two common interview situations.
- Every curated scenario has two opening choices, a distinct scripted follow-up after each, two possible replies and a response-specific explanation. The third part remains optional own-words rehearsal. A one-part quick rehearsal uses the same first prompt and choices. Existing default/onboarding scripts, scenario IDs, progression and persistence are unchanged.
- The done screen says "Responded to a follow-up", not that a conversation continued; leaving, pausing or declining can be appropriate choices. No actual response or outcome is predicted, scored or logged.
- At accessibility text sizes, feedback is a scrollable panel underneath the existing close/progress header; it includes the selected reply and vertically stacked actions. Normal sizes keep the gold feedback sheet. Test default, AX3/AX5 and Reduce Motion before release. Editorial, localization and device review remain required.

## 40. Practice and getting ready

One feature, three ways in: 7 or 14 practice days, an event's steps once more (section 34), or a single rehearsal. The first two are the same plan (`RepeatPlan`), page and row, called getting ready a little every day.

- **Practice (boards 199, 200, 202)** has one main card. That's Pip's rehearsal, or today's practice while they're getting ready. Under it: "Your own challenge", then "Something coming up?" (or today's rehearsal as a row), and "More to practise". That page holds the six situations with six rehearsals each, and "From your steps": Try one again, Your lesson ideas, What you've prepared for and, after the summit, More to explore. A row shows only when it has something in it.
- Once today's practice is done, or without Pro, the plan is a row and Pip's rehearsal is the main card again.
- **Beyond the summit:** after completing a path, the settled Climb card names the next climb open to them as its main button ("Start Public speaking"), with Celebrate and Keep practising beside it; Keep practising is primary when no climb is left. The summit celebration also leads directly to Practice, retains sharing and offers another available path without resetting the finished one. With no pending preparation or upcoming event on the selected path, Practice features one optional exercise from the unused bank, rotating by saved home civil day and existing seed. Show the actual skill and allow immediate private practice. The searchable, skill-grouped More to explore library is one row in More to practise, and nowhere else.
- A later visit may suggest a different exercise without tracking private rehearsal responses or claiming it has never been practised. Active preparation and relevant upcoming events always take precedence. The ordinary personalized rehearsal, personal challenges, event programs and earned reviews remain accessible. Rehearsal completion stays at 60 climb steps; no extra XP, countdown, streak, mandatory session, new paid gate, or progress reset. At accessibility sizes the summit celebration scrolls and the stats stack.
- **"Something coming up?" is one flow, from Practice and from You:** what it is, when, then "How do you want to get ready?": climb up to it, one rehearsal now (free), or a little every day (Pro). The daily plans on offer are the ones that fit before the day. One rehearsal asks which of six is closest and opens it. A phone call has rehearsals only, so it skips both questions.
- **While the climb is for an event,** Practice doesn't ask again: its row names the event and opens the other two ways.
- **A little every day:** 7 or 14 days, what to practise more, then the actual practices before anything starts. Seven days use the event planner's priorities; fourteen include nine core steps and five for the concern, or a balanced mix. One a day, breaks change nothing, and it can be stopped at any time. No new exercise bank or second progression engine.
- **On You** the plan has its own row above "Something coming up?", which always stays and adds an event to the climb: a plan has no end date and must never stand in the way of a real event. One plan off the climb at a time.
- Every practice opens on the private version, with Gentle and Standard to choose from. Completion records preparation, never proof that the event happened. No sparks, camps or steps on the climb.
- Preview, stopping, "What you've prepared for" and all rehearsals stay free. Starting and continuing need Pro.

V6 stores the explicit optional program length with the existing RepeatPlan records. Earlier manifests and backups migrate without changing dated runs or earned steps; do not downgrade to V5-only readers. Verify Swift core, macOS simulator build, reviewed default/AX3/AX5/Reduce Motion visuals and StoreKit access before release. Program exercises remain draft content requiring qualified editorial review.

### Preparation history and retry

- After a completed preparation practice, Growth links to the same read-only "What you've prepared for" history available in Practice. Active, finished, stopped and expired runs keep their original count; a detail page lists only earned exercise titles, the authored skill and recorded home date. Nothing claims which version was used (older and current runs save days, not variants), an event outcome, or another climb completion.
- If a practice cannot be saved, keep the exercise and selected version visible, show a plain retry message, and reset the slide so the same durable action can be retried. No success animation before the write. The paid action holds the existing model operation lock across verified StoreKit access and persistence. Free history and stopping remain available.

### Rehearsal hand-off and weekly evidence

- A completed private rehearsal shows what was actually practised (skipped parts excluded) and, if it matched today's exercise, the named destination with "Go to today's step." Use the existing Climb route and show the same exercise's ordinary task; the user still chooses a version and starts explicitly. If the destination changed, return to Climb without automatically opening a different task. On "Back to my challenge," the chosen line comes back as an optional cue for that challenge only. No recording, saved answer, extra spark or automatic escalation.
- Growth's existing weekly card adds a concise comparison of paired before/after answers (less, as or more nervous than guessed) when available, plus logged moments and completed own challenges when nonzero. Counts use the selected path and last seven home civil days, are not a clinical or performance score, and are not tied to Pro. Keep the existing version/rating recap and accessibility reflow.

### Personalized Practice suggestions

- The existing Pip suggestion card names a specific scenario that fits the current exercise's authored skill or an explicit upcoming event concern; when no exercise is ready, it can rotate to a different skill inside the relevant situation using saved practice only. Explain the actual reason in one or two lines, separately from a short/private pace. No "weakness" label, score, missed-day penalty, or recorded rehearsal. While an off-climb program is today's priority, the secondary rehearsal fits its preparation rather than routing to a different climb.
- Below the existing actions, a single optional "Try one again" card can surface a hard-rated earned exercise after the existing breathing space, with the same private rehearsal, contextual options and cooldown used in More to practise. Suppressing one never deletes earned history or dismisses a completed rehearsal. No recommendation during a pending preparation program, an under-way climb attempt, or an event within two days; nothing blocks the primary action. Use existing native controls, card tokens and accessibility reflow.

## 41. Keeping their place

iOS closes apps in the background without asking. Coming back should feel like they never left (`KeptPlace`, `PlaceKeeper`):

- **Setup** opens where they stopped, for seven days. Only the goal, the date and the line are kept; how they feel and what worries them are asked again. Back to the goal page starts over, and saving setup deletes it.
- **Unsaved words** (a step's note, a brave moment, their own challenge) wait in the same field until they're saved or discarded. There's no message about it: the words are simply there. Photos that weren't saved are picked again.
- **The tab, and today's step if it was open,** come back within an hour. After that the app opens on Climb. A link or a reminder they tapped always goes first.
- **Chats with Pip start over.** What they answer there is never written down.
- It's one small file beside the progress, encrypted while the phone is locked, never in a backup file they export, and gone when data is erased or a backup is restored. It never counts as progress.

## 42. Touching the page (boards 276-282)

If something looks touchable, it answers. If there's something useful behind it, it opens.

- **Pip** (`TouchPip`) squashes under the finger, hops on letting go and says a short line, a different one each time. The face and the line go back to normal after four seconds. It answers on the Climb, on a lesson's idea, and where something was just finished. Small Pips beside a tip stay still.
- **The answer fits the moment** (`PipMoment`): no hop after a hard step or while Pip sleeps, only one slow breath.
- **The "Next" chip** shows the step after today's. It can be read there, not started. **The "Camp" chip** opens that camp's guide.
- **Touching is never progress.** No sparks, no counting, nothing saved, no sound; only the soft tap of a button.
- **Reduce Motion:** Pip lights up instead of moving. **VoiceOver** gets "Look at the next step" as an action on the trail. Pip's play stays hidden, because there is nothing in it to miss.
- **Very large text:** the trail gives way to a page with its own buttons. Elsewhere Pip moves without its bubble.
- **A stone ahead** rocks and says "Step 6". It doesn't open. **A camp's stone or tent** opens that camp, like its chip.
- **The flag** waves and says how many steps are left, the real number. A label on the trail goes after 2.5 seconds.
- **The platform Pip stands on at the end of the free steps and at the summit** opens what was kept from that step. On other days the steps behind are under the card, and the sparks chip opens them.
- **Hills, sky and sun** give one soft ring under the finger; a cloud close by drifts aside and comes back. These pieces are drawn apart from the scene (`TrailTouch.swift`), so a touch never redraws the whole mountain every frame.
