# App Store page and release checklist

The texts, category (Lifestyle), free price, all countries, manual release and the four products are entered in App Store Connect as drafts (30 December 2026). Nothing has been submitted.

## Text

- **Name:** BoldShift
- **Subtitle (28/30):** Small brave steps, every day
- **Keywords (98/100):** shy,introvert,speaking,assertive,anxious,courage,social,talk,habit,practice,small talk,self,esteem
- **Promotional text (131/170):** One small, real-world step a day. Guess how nervous you'll be, try it, and see how it really went. No account, no ads, no pressure.

**Description**

Confidence is a skill. BoldShift helps you train it, one small real-world step at a time.

Pick a path: social confidence, public speaking or assertiveness. Each day brings one short step, such as asking a simple question or saying "I don't know" out loud. Every step has a gentle version and a private one.

SEE HOW IT REALLY WENT
Before a step, say how nervous you are. Afterwards, say how it was. Over time you can see how your guesses compare with what happened.

REHEARSE FIRST
Learn one idea in a minute, then practise what to say with Pip, a small flame who grows with every step you take. Say it out loud if you like. Nothing is saved or scored.

KEEP YOUR BRAVE MOMENTS
Spoke up in a meeting? Said no? Keep it. Add a note or a photo when you finish a step, and look back later.

NO PRESSURE
No deadlines, no leaderboards and nothing to lose when you miss a day.

PRIVATE
No account, ads or tracking. Your progress stays on your iPhone, and you can lock the app.

FREE AND PRO
The first 7 steps are free on two paths of your choice, and so are the lessons, your journal and every rehearsal. BoldShift Pro opens all 60 steps on all three paths, as a monthly subscription or a one-time purchase.

BoldShift is communication skills practice, not therapy or medical care.

Terms of use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/

## Screenshots to take (iPhone 6.9-inch, light mode)

1. Climb with today's step: "One small brave step a day"
2. "How nervous are you?": "Guess how it will feel"
3. Done page with the comparison: "See how it really went"
4. Rehearsal: "Practise what to say first"
5. Growth with the chart: "Proof in your own answers"
6. A past step with a note: "Keep your brave moments"

Use made-up progress only. The chart must match the text beside it.

## Answers for App Store Connect

- **App privacy:** Data Not Collected. The app makes no network requests of its own.
- **Encryption:** none beyond what iOS provides (`ITSAppUsesNonExemptEncryption` is false in Info.plist).
- **Category:** Lifestyle.
- **Notes for review:** No sign-in. Steps 1 to 7 are free on two paths, one a day. The third path and getting ready a little every day (Practice › Something coming up?) come with Pro. The microphone and speech recognition are optional, run on the iPhone only, and are asked for on the first tap (journal and rehearsals). Pro is offered in You › See plans, in the camp guide from Camp 2, and after step 7. Lifetime is sold at its launch price. A lower welcome price can appear after the plans page is closed once the first 7 steps are done. Restore and Manage are on the plans page. Privacy policy: You › About, and the plans page.

## Only the owner can do

- [ ] Put `docs/PRIVACY_POLICY.md` on a public web page, with a date and support address, then set `ProLinks.privacy` and the same address in App Store Connect.
- [ ] A support page address.
- [x] Paid Apps agreement.
- [x] Create the four products (`docs/storekit-setup.md`) with prices.
- [ ] Add a review screenshot to each product, and submit them with the first version.
- [ ] App privacy answers, content rights, copyright and a contact for App Review.
- [ ] Age rating questionnaire, and whether to offer the app to children.
- [ ] Have a person read the 465 exercises, 60 lessons and 36 rehearsals.
- [ ] Try it on a real iPhone (`docs/device-verification.md`): purchase and restore in the sandbox, Face ID, camera, dictation, reminder buttons, Lock Screen widgets, Live Activity.
- [ ] Archive, upload to TestFlight, then submit.
