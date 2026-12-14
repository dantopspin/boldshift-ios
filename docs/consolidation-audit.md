# Consolidation audit

- Removed dead runtime content keys: legacy bonus/quotes/why/achievements/weekThemes/xpLevels. Revised 60 optional exercises, 57 original non-attributed reminders, 60 generic practice notes, and camp names; supplement is not bundled. Historical IDs and XP for all primary steps unchanged. No new reward implementation.
- Decode-time curriculum ordering eliminates repeated sorting; bounded day lookup for next and map. Journal computes its grouping once per body and no longer falls back to a stale private profile. These are source optimizations, not measured frame-rate improvements.
- Onboarding backup confirmation is derived from one optional candidate, removing inconsistent boolean/count/data states. Dismissal clears the payload. Other backup/recovery and destructive flows remain separate and require their own review.
- Motion tokens unchanged; camera scaling/crossfade and scoped press feedback retained. Actual animation performance, AX sizing, rapid navigation and privacy snapshots remain device gates.
- Localization: English source catalog and explicit dynamic display/error string localization. No Russian/Kazakh translation or complete extraction claim. See localization.md.
- Latest core CI passed before this batch; native build was still running. New revision not verified. No manual reruns.
