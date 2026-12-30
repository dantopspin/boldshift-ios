# BoldShift Codex follow-up — December 30

Base: `d8fcbd9bece96ccbcb30b70d16a32a7b75e67c45` (`integration/dec29-hardening`). This is an isolated follow-up, not a release or merge into main.

## Changes
- Explicit context for all 465 exercise IDs × 3 versions; uncertain/flexible exercises use general practice rather than guessing. All five event curricula and repeat steps are event preparation, not completed real events. Context is authored intent, not confirmation of the user's behavior. Tags are conservative drafts, not clinical or professional validation.
- The same bounded two-candidate ranker now prefers new skills, a chosen situation, lower practice count and longer spacing in that order. It never changes a saved V5 choice, a started/deferred exercise, the first preview, difficulty, rewards or event overrides. Existing time preference still controls version suggestions; no invented time estimates. 57/180 slots have different main skill labels, so ranking remains constrained by the catalog.
- 18 draft mini-lessons on steps 8, 14 and 21 (both variants of each slot, all three paths); 60 lessons in total. No new learning engine and no lock on application. Original exercises, copy and IDs are intact. Human editorial review is still required.
- Validate repeat-plan IDs against their situation's catalog, archive references, lesson keys and planned versions, and tighten date invariants. Refuse invalid restores instead of showing blank practice. V5 schema unchanged.
- Avoid welcome offers on explicit hard-rating days and repeat event days. No SKU or price changes.
- Recommendation snapshot adds explicit goals. Screenshot comparison fails if the known baseline is missing, tests the comparator against a deliberate pixel change and prefers its reviewed simulator in CI. No automatic update of golden images.

## Verification boundary
The working environment has no Swift compiler or Xcode. The existing GitHub gate must compile and run Swift tests and app tests. The text snapshots were independently generated using a deterministic port of the ranker that first reproduced the entire old fixture byte-for-byte. Static design/content verification and catalog comparisons are run separately. Do not claim that Xcode or hardware tests ran here. The Growth screenshot may legitimately change and must be reviewed and recaptured on the documented simulator, not blindly updated. Keep all original screenshot baselines until that review.

Before merge: green CI, actual reviewed screenshots (including AX1–AX5, Reduce Motion, light/dark), iOS 18 plus supported latest runtime, real iPhone privacy/speech and StoreKit QA, editorial review of all draft content. Annual pricing, publication and privacy-policy details remain owner/product release decisions.
