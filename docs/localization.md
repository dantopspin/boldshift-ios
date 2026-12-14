# Localization infrastructure

English is the only supported shipped locale today. Localizable.xcstrings is an English source-language catalog; SwiftUI literals and explicit String(localized:) wrappers are extractable by Xcode. Source extraction is enabled. Some dynamic/interpolated copy still needs an extraction review after a native build. Never add ru/kk to advertised supported languages until UI, primary curriculum, legal copy, notification text, plurals, accessibility labels and screenshots have been translated and reviewed.

## Curriculum contract
Content/content.json is the canonical English source. Persisted identifiers (path raw values, numeric challenge IDs, day, XP, variant enums, dates) do not change by language. For future translations use locale-specific text overlays keyed by challenge ID, not a separate progression catalog; validate complete fields and fall back per missing text, never change canonical validation or awards. Supplemental.en.json is separate editorial source, not bundled or displayed. User-entered journal and practice text is not translated.

## Suggested first target locales
Russian and Kazakh are proposed, not enabled. Confirm priorities before translation. Review native phrasing and glyph coverage (brand fonts may require system fallback), long text, pluralization, VoiceOver and date/number formatting. Use StoreKit's localized product price/name. Add InfoPlist localization for Face ID purpose and App Store metadata before release. No online translation or runtime network dependency.
