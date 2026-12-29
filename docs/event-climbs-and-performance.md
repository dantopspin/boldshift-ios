# Event climbs and performance evidence

## Event planning

The 360 everyday exercises are unchanged. Five event packs contain 21 authored
exercises each (9 general and 3 for each of 4 worries), for 465 exercise IDs and
1,395 standard/gentle/alternative variants across the catalog. Presentation
IDs 2001–2021 are unchanged; 2101–2121 are interviews, 2201–2221 networking,
2301–2321 difficult conversations or negotiations, and 2401–2421 meetings.
The existing local event planner selects a subset to fit the date, worry,
remaining slots and available days, preserving the opening line and (if there
is room) the full rehearsal. No third-party package, backend, or data schema
change. Old backups continue to contain their original IDs.

Onboarding routes each option to its event pack. Existing users use the
concurrently added You > Something coming up? flow: its event picker, preview,
payment access, countdown-only and path travel are reused. The plan shows the
actual path, first reserved slot and free/Pro boundary. Completed or already
assigned everyday steps are retained. Already earned event IDs are not offered
twice. A closed event may be followed by another in the same situation; a new
situation is available only when the prior event pack has no completed or
reserved exercise. The existing single-event storage model cannot yet retain
separate historical packs without a history-aware migration. The picker explains
unavailable climbs and private rehearsals remain available in Practice. This
prevents orphaning earlier activity rather than changing the backup format.
No claim of clinical treatment or guaranteed result; difficult-conversation
exercises remain private and optional.

## Source-level performance pass

- The curriculum builds immutable indexes on decode for candidates by path/day,
  everyday ID by path, and event ID. Lookups no longer filter a 60-item alternate
  array, concatenate both 60-item banks, or scan event packs. This trades a
  bounded amount of index storage and decode work for cheaper repeated reads.
- Single-title panels resolve just the required slot; the entire 60-step path
  is only resolved where its titles are needed (trail and guide).
- The Practice recommendation is calculated once per view body, not again for
  each use. Static Pip illustrations no longer instantiate a paused timeline,
  observe scene changes, or subscribe to power-state updates. The animated idle
  Pip keeps the existing 30 Hz, 28.6-second cycle, Low Power Mode, Reduce Motion
  and visible/active gates.
- Existing asynchronous catalog/profile bootstrap and audio prewarming stay
  unchanged. No actual launch-time, memory, CPU, animation or battery improvement
  is claimed until measurements are collected.

## Measurement procedure

**Core trend**: on macOS, `swift test --filter catalogLookupTrend` prints catalog
decode/validation duration and 145,800 indexed lookups with a deterministic
checksum. No timing threshold is enforced in normal CI. The full core suite tests
event packs, history, date changes, slot order, and lookup correctness.

**Simulator trend**: run on the same Mac and same booted simulator, in Debug,
with no other builds running:
```sh
BOLDSHIFT_DESTINATION='platform=iOS Simulator,id=<simulator-UDID>' \
  sh Scripts/check_performance.sh
```
The script runs the opt-in performance UI suite and preserves a timestamped
xcresult in build/. It seeds a small synthetic profile once (outside measurement)
then preserves that state across launches. Five recorded iterations measure
process launch to responsive and a full main-tab cycle (elapsed time, app CPU,
physical memory and UI hitches). Use Xcode's result inspector to compare on
identical host/simulator/OS/build settings; simulator metrics may be unavailable
on some runtimes. These are terminated-process relaunches, not guaranteed
filesystem-cold launches. This suite is intentionally outside the required
functional UI regression suite; noisy timing/unsupported metrics should not
gate a pull request.

**Release device gate** (still pending when the source pass is made):
1. Install signed Release builds from the before and after SHAs on the same
   supported iPhone, with the same synthetic profile size, OS, brightness and
   Low Power Mode setting. Record Xcode Instruments App Launch (fresh process,
   10 launches including post-reboot) and time until the Climb is usable.
2. Use Allocations/VM Tracker over 20 tab cycles, plan creation, rehearsal,
   completion, growth calendar, and returning from background. Compare
   peak physical footprint and retained footprint after settling; inspect leaks.
3. Use the animation/hitch instruments while scrolling the trail, using
   sheets, and switching tabs. Check normal and Reduce Motion paths.
4. For battery, record Energy Log or equivalent on the iPhone for a 5-minute idle
   Climb, 5-minute idle background, and identical active 5-minute session.
   Record thermal state, power mode and interruptions. Compare repeated
   measurements; simulator CPU is not a battery measurement.
5. Repeat first-event creation and persistence on a signed TestFlight build.
   Keep the measurements and xcresult/trace artifacts with the tested SHA.

No physical-device results, Release measurements, or visual simulator inspection
are available in the current Linux editing environment. Release build and native
regression verification remain the macOS CI/device gate.
