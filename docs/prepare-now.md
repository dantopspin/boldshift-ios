# Prepare Now — first implementation

- Native implementation reuses RehearsalScript / RehearsalSession; no dependency, server, permission, or persisted data change.
- References: [Narratore](https://github.com/broomburgo/Narratore) (content/execution separation), [SwiftInk](https://github.com/Meorge/SwiftInk) (choice-dependent narratives). No upstream source copied or vendored.
- "More to practise" on Practice leads to 36 scenarios (six per existing category), starting with the onboarding preference; "Something coming up?" leads to the same ones. Each scenario exposes an immediate cue, one-part quick practice, and a three-part full rehearsal. Six existing scripts reused; eighteen original additions, six of them from December 30: keep a chat going, say you missed something, leave a short message, find your way back, look for a middle way, and talk about something that went wrong.
- All are currently available without modifying the approved entitlement policy. Practice still grants no journey XP, completion or reward. Answers remain transient, including after cancellation or process termination; do not describe this as resumable persistence.
- New copy requires editorial, safety and localization review. Durations are not guaranteed. Native UI, AX3/AX5, Reduce Motion and device verification remain release gates. Existing onboarding, recommendation rules, purchase and persistence unchanged.
- Full adaptive scheduling and deeper branching are separate work; do not duplicate the existing bounded dialogue engine or apply memory-retention scores to confidence.
