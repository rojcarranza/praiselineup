# Praise Everywhere iOS app

SwiftUI app for iPhone and iPad (iOS and iPadOS 27.1 minimum). Build with Xcode 27.1.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild -project ios/PraiseEverywhere.xcodeproj -scheme PraiseEverywhere \
  -destination 'platform=iOS Simulator,name=<device>' test
```

- `PraiseEverywhere/DesignSystem/Tokens` – tokens generated from the delivered CSS (`python3 ios/Tools/generate_tokens.py`), colour, spacing, motion and type helpers.
- `PraiseEverywhere/DesignSystem/Components` – the 27 design-system components.
- `PraiseEverywhere/DesignSystem/Fonts` – Figtree, Newsreader and JetBrains Mono (TTF) with their SIL OFL texts.
- `PraiseEverywhere/App`, `Screens` – the adaptive shell (iPhone tabs, iPad sidebar), Settings and the Design system gallery.
- `PraiseEverywhereTests` – token parity against the CSS, fonts, settings. `PraiseEverywhereUITests` – accessibility audit of every page.

The project uses folder-synchronised groups: add a file to a folder and it is in the target.

Launch argument `-peRoute sunday|library|tools|team|settings|gallery|gallery-<group>` opens a page directly (used by tests and screenshots).
