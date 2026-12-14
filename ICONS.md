# BoldShift branded icon system

Reference: ronykax draw-icons methodology, reviewed 2026-12-14. No external icon package or script is installed. The original SwiftUI Canvas marks live in DesignSystem/BrandGlyph.swift.

- Use custom marks for branded camp, summit, practice and Pip only. Native SF Symbols remain for navigation, checks, privacy, sharing, and deletion.
- Canvas: 24×24 normalized units; live area roughly 20×20, round joins and ends, 1.7-unit outline, straight-on view. GoldText outline and goldTint fill for reward marks; Pip alone uses the approved three-stop gold gradient. No raw colors in views.
- Shared shape grammar: triangular summit, centered ridge/entry, small flag and softly rounded geometry. Use the same geometry for all marks at a given size; decorative marks hidden from VoiceOver, with adjacent descriptive text.
- Current sizes: 32pt in UI, 116pt for poster artwork. Pip's poster mark is a prototype, not final character art. Inspect at actual display sizes and with larger text before shipping. No claim of a complete icon set.

Pip refinement: consistent upper-right highlight, rounded cheeks and a restrained smile. Use the same spark glyph in onboarding, Trail, rehearsal and posters. No continuous idle loops. Final illustration review remains pending.

App icon prototype: opaque, full-bleed 1024×1024 RGB PNG, pale sky/mountain backdrop with gold Pip. System applies the corner mask. This is a provisional source-generated asset, not final visually reviewed artwork.
