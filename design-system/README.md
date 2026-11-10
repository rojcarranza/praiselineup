# Jubal design system

The design team's design system for the Jubal iPhone and iPad app. Everything in [`delivered/`](delivered/) is exactly as the team delivered it; this README is the only file added.

- Live design: [Jubal in Claude Design](https://claude.ai/design/p/3c886467-97fe-4bdc-a1f1-23ff9e4c0194). Design and UI changes start on that page; export it and replace `delivered/` as below.
- Source: `Jubal Design System.zip`, exported 10 November 2026 (485 files). It replaces the 2 November Play Skillfully delivery, which stays in this project's git history.
- Zip SHA-256: `876f36509dd46d039a3a918f2b3d943279766dbf36af8460f9cadcca1ad68ba8`
- Start with the team's own guide, [`delivered/README.md`](delivered/README.md): brand, voice, visual rules, iconography and the UX decisions that differ from the [PRD](../docs/PRD.md).

The delivered files sit one folder down so that this README stays the project's own.

## Notes for the iOS build

- The tokens and components are web references. The SwiftUI app re-creates them; it does not ship the CSS or JSX. `python3 ios/Tools/generate_tokens.py` turns `delivered/tokens/*.css` into the app's tokens.
- Display text and the wordmark are Newsreader Medium (static files, bundled with their OFL texts); UI text is Figtree; ChordPro and codes are JetBrains Mono; Newsreader italic is for scripture lines only. The width axis (88%) is not applied: SwiftUI loads the file at its default width.
- The app icon has light, dark and tinted versions in `AppIcon.appiconset`, built from `delivered/assets/logos/app-icon-square.svg`, `app-icon-dark.svg` and `app-icon-tinted.svg` with no alpha channel. The Logo and LogoReversed images are copies of `jubal-lockup.svg` and `jubal-lockup-reversed.svg`; a unit test fails if they differ.
- Icons are Lucide stand-ins for SF Symbols; the app uses the SF Symbol.
- The component gallery (Design system) is not in Settings; it shows only when a run is launched with `-peDesignSystem 1`, which the accessibility tests do.
- `delivered/uploads/` holds a stock-image search screenshot and a gold lyre reference of unknown origin: references the team worked from, not licensed art. Do not use them in the app or marketing.
- `delivered/github.md` and `delivered/ui_kits/ios/README.md` say Genesis 4:21 is on Welcome, but the drawing and the brand book show no verse; the app follows the drawing.
- The generator skips italic type styles, so `type-tagline` and `type-scripture` have no `JBText` case; the app draws them with `JBFont.display(_, italic: true)`.
- No keys, tokens, passwords or email addresses are in any text file of the zip.

## Updating

When the team sends a new version, replace `delivered/` with the new zip's contents as a whole, then update the source lines above.
