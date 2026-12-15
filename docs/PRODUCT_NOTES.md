# Product notes: what to refine next (2026-12-15)

Notes from using the app on the simulator while building the step flows. Nothing here is built yet. Each note says what was seen, why it matters, and a suggested change. Ordered by impact.

## 1. Flow

**Starting a step takes five taps and shows the same step twice.**
Climb card "Start" → step sheet (title, description, tip, versions) → "Start step" → full-screen "Ready" page (title, version and tip again) → "I'm ready" → slide.
The step sheet and the Ready page repeat each other, which slows the moment down instead of making it feel weighty.
*Suggestion:* make the sheet's "Start step" go straight to "Make it yours" (the slide), with the chosen version as a line above it, and drop the Ready page; or drop the sheet and let the Ready page hold the version choice. Either keeps the ritual and removes the repeat.

**The rating page's main button says "Skip".**
With no rating chosen, the big primary button reads "Skip", which invites skipping, and the rating feeds Pip's suggestions.
*Suggestion:* a primary "Continue" that is enabled once something is chosen, and a quiet "Skip" text button under it (as "Not now" and "Back" are elsewhere).

**The success screen ends the moment with empty space.**
Below the sparks chip, half the screen is empty before "Back to my climb".
*Suggestion:* a small "Tomorrow" card with the next step's title ("Next: It Is Fine Not to Know"), so the moment ends with a pull forward, not a blank. At a camp, the quoted note already fills this well.

**After "Off you go", nothing carries the step into the real world.**
Once started, the app has no further part to play until "I did it".
*Suggestion:* this is the Live Activity in HANDOFF (today's step and, after a rehearsal, the line to say). It's the biggest product gap.

**A photo can't be added after finishing.**
If someone skips the photo but takes one later, there's no way to attach it.
*Suggestion:* "Add a photo" in the journal entry's note editor, using the same picker.

## 2. Visual hierarchy

**Climb has four things floating over the scene at once.**
The "Next · Step 8" chip, Pip's bubble, the sparks chip and the bottom card, plus the title line. The card is the action, but the chips compete with it.
*Suggestion:* show Pip's bubble or the Next chip, not both, and let the bubble fade after a few seconds. The sparks chip could sit in the card's header line.

**The camp guide is hard to find.**
It now opens from the grey line under the title ("Step 7 of 60 · First steps ›"). The chevron is small and the line reads as a caption.
*Suggestion:* make the camp name its own small tappable pill (tent icon + "First steps"), or add a camp row to the step sheet.

**The journal repeats a strong blue call to action on every entry.**
Each entry without a note shows "Add a note about how it went" in bold blue, so a list of ten entries is ten loud links.
*Suggestion:* the full link on the newest entry only; older entries show a quiet "Add a note" in secondary ink, or a pencil icon.

**"Choose photo" and "Take photo" look disabled.**
They are pale tiles on a pale background.
*Suggestion:* use the path tint with an action-coloured icon (as the selected rating option does), so they read as buttons.

**Growth is one long scroll.**
Stats, a full month calendar, the photo row, then the journal. The calendar takes the most room for the least information.
*Suggestion:* a compact week strip by default that expands to the month, so the photos and journal sit higher.

## 3. Content and copy

- Step descriptions end with timing tags in brackets, such as "(10s)" (43 steps). On screen they read like leftover notes. Show the time as a small chip ("About 10 seconds") or drop it.
- 7 step titles are over 30 characters and wrap on the Climb card (`Scripts/content_lint.py`).
- "Practise privately" (a version) and "Practice" (the tab) are close but different things. Consider "Write it out" for the version.

## 4. Interface details

- **Dark mode:** the app forces light mode (`.preferredColorScheme(.light)`) and every `Palette` colour is a fixed hex. At night this is a bright screen. Worth a dark palette before release; the trail scene needs its own night colours.
- **Content under the tab bar:** on You, the "Need more support?" row was seen through the floating tab bar mid-scroll. Check that the last row on each tab can scroll fully clear of the bar.
- **"Too hard" Pip:** the encouraging face's raised eyebrows can read as surprised on the success screen. A softer face (closed smiling eyes, as "listening") may land better after a hard step.
- **Large text:** the step flows passed the accessibility audit but haven't been looked at by eye at the largest sizes (AX5). The success screen and the memory page are the ones to check.

## 5. Ideas worth deciding

- **Flip-over camp medallions** in Growth: tilt with the phone, flip to show the date reached and that day's note.
- **Photos in backups:** today a JSON backup leaves photos out. A restore on a new phone loses them silently; at least say so on the Backup screen.
- **One "steady yourself" breath** before the slide (10 seconds, skippable), for steps rated too hard last time.
- **Monthly recap:** on the first open of a month, one card with last month's steps, a photo and a quoted note. Not a streak; a look back.
