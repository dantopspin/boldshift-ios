# Legacy BoldShift reuse audit — 2026-12-14

Source snapshots: [web](https://github.com/dantopspin/boldshift/tree/0a21ed810f5af4a497028dfe9a719bf370308037), [Rork/Expo](https://github.com/dantopspin/rork-boldshift/tree/6dcc042b0441da5c92877827c72b2202158c9160). Read-only review of legacy repositories; native BUILD_PLAN.md, DESIGN.md and AGENTS.md govern conflicts.

| Source | Finding | Native decision |
|---|---|---|
| Rork expo/components/StreakCalendar.tsx; expo/providers/ProgressProvider.tsx | Real completedDates history; calendar mixes civil dates with UTC completion keys | Native 28-day practice calendar from persisted completion ordinals, independent by path; no fake streak squares or inferred confidence. |
| Web src/components/PathPreviewModal.tsx | Preview phases before committing to a path | Reuse interaction concept with current 60-stop journey and eight camps, not old phase thresholds. |
| Rork expo/app/(tabs)/journey.tsx and expo/components/PathNode.tsx | Collapsible sections, node state, camp markers, post-dismiss celebrations | Reference Map layout; native state derived from committed history. Keep one primary action. |
| Rork expo/data/achievements.ts | Actual unlock conditions, including compound 25 completions AND longest streak >=20 | Preserve stable IDs where useful; fix halfway to 30 (already corrected in JSON). Avoid duplicate 30-stop rewards and perfection/shame framing; prefer achievement based on completed stops. |
| Rork expo/app/(tabs)/journal.tsx | Mood filters, grouping by month, edit flow | Adopt after optional mood is modeled separately from challenge difficulty; keep journal accessible without entitlement. |
| Web src/components/ShareCard.tsx | Progress-only share cards | Rebuild as optional camp posters; default exclude notes, mood, sensitive path and identity; explicit preview before sharing. |
| Both bonus challenge modules | Extra daily activities | Adapt reviewed content into on-demand Practice. Do not inflate streak, progress or confidence scores. |
| Rork expo/assets/images | App icon, splash assets | Inspect actual pixels and provenance before reuse; not imported in this audit. |
| Web src/components/DataExportImport.tsx | Schema checks, bounds, import confirmation | Native versioned backup already exists. Legacy format lacks reliable per-completion dates; do not fabricate dates or import as native without migration design. Rork uses different bundle identifier, so no automatic sandbox access. |
| Rork expo/components/TaskModal.tsx + journey.tsx | Photo evidence UI drops photoUri in completion payload and requires note/photo | Do not copy. Completion independent of reflection, optional media only after durable file lifecycle and deletion tests. |
| Web useProgress.ts; Rork ProgressProvider.tsx | UTC date keys, destructive switch, checksum reset and auto-freeze rewriting completion dates | Do not port. Native civil-day policy, independent paths, no silent reset and real completion records are authoritative. |
| Web pushNotifications.ts | Browser setTimeout scheduling | Replace with native opt-in UNUserNotificationCenter, one stable identifier per practice reminder. |
| Web Supabase/RevenueCat and Rork subscription provider | Legacy service integration and entitlement logic | Do not port. Local-only and verified StoreKit2 as approved. |

Neither legacy app was built or visually tested during this audit. The web tree contains a tracked .env; values were not inspected or copied. Owner should verify it contains only intended public configuration, and rotate any exposed secrets if necessary. Do not copy environment files or legacy service IDs into this public native repository.

## Native follow-up
- Added path preview based on actual curriculum titles, a collapsible nine-section Map, and pure derived camp/summit state. Camps are at 7,14,21,28,35,42,49,56 and summit at 60. No new persisted reward state or calendar requirement. Native map is an accessible functional list, not the final camera artwork.
