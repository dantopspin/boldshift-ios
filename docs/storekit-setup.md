# StoreKit setup (development)
Proposed App Store Connect IDs:
- com.dantopspin.boldshift.pro.monthly — auto-renewable, one month.
- com.dantopspin.boldshift.pro.weekly — auto-renewable, one week, in the same subscription group, one level below Monthly.
- com.dantopspin.boldshift.pro.lifetime — non-consumable.
- com.dantopspin.boldshift.pro.lifetime.welcome — non-consumable, the same access at the welcome price. It only shows when its price is lower than Lifetime.
Prices are in BUILD_PLAN.md; prices in the UI come only from StoreKit. No trial or yearly subscription. Until Weekly exists in App Store Connect, the plans page says some plans are unavailable. These products have not been created or approved in App Store Connect. Configure actual products, agreements, tax and banking, localization, screenshots, subscription group and sandbox testing before shipping. Add a verified public privacy-policy URL and App Store legal metadata. The standard Apple EULA link is provided, but a privacy description is not a substitute for a published policy. No paid access is derived from progress backups or local preferences. Verified StoreKit current entitlements are re-read at the paid action boundary. No widget extension yet: app group/signing and minimal read-only shared snapshot design must be resolved first; do not share journal data or duplicate the primary store writer.

Grace period: access extends only when subscription state is inGracePeriod and both transaction and renewal info verify, with a future gracePeriodExpirationDate. Nominal verified entitlements remain usable if status lookup fails; no grace inferred from billing retry. Test real StoreKit grace and status lookup latency before release. Erasing local data does not cancel or revoke an Apple purchase.
