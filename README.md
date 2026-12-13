# BoldShift

Confidence is a skill. Train it. A flexible 60-stop journey of real-world communication practice. Native SwiftUI, iOS 18+.

- BUILD_PLAN.md: approved decisions and release gates.
- DESIGN.md: design and interaction rules.
- Content/content.json: draft curriculum; review required before shipping.
- Package.swift: dependency-free Swift 6 domain and regression tests (swift test).
- Reference/Kavsoft: reference-only samples, excluded from app targets.

Design mockups: https://claude.ai/artifact/3CLeoLckmMVWq7o1qnsLVW

## Development

Open `BoldShift.xcodeproj` with Xcode and select the shared BoldShift scheme (iPhone, iOS 18+). The current build is an internal vertical slice, not a release candidate: first seven exercises per path, prototype trail art, system typography fallback, scripted practice and saved completion history. No purchase simulation or speech permissions.

Read AGENTS.md before coding. Verify with:

```sh
swift test
python3 Scripts/test_design_lint.py
python3 Scripts/design_lint.py
python3 Scripts/test_contrast.py
xcodebuild -project BoldShift.xcodeproj -scheme BoldShift -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

App targets compile the same pure Swift domain sources tested by SwiftPM. No widget or release signing is configured yet. Full curriculum review, typography assets, privacy/data recovery, StoreKit and simulator/device accessibility checks remain release gates.
