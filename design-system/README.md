# Play Skillfully design system

The design team's design system for the Play Skillfully iPhone and iPad app. Everything in [`delivered/`](delivered/) is exactly as the team delivered it; this README is the only file added.

- Source: `Play Skillfully Design System.zip`, received 2 November 2026 (253 files, 5.44 MB unpacked). It replaces the 28 October Praise Everywhere delivery, which is kept by the team in `delivered/archive/praise-everywhere/`.
- Zip SHA-256: `59a08a26e9495e46531e57d091f79877a0b52918f4156ee11618015053739853`
- Start with the team's own guide, [`delivered/readme.md`](delivered/readme.md): brand, voice, visual rules, iconography and the UX decisions that differ from the [PRD](../docs/PRD.md).

The delivered files sit one folder down because the team's `readme.md` and this `README.md` would be the same file on macOS.

## Notes for the iOS build

- The tokens and components are web references. The SwiftUI app re-creates them; it does not ship the CSS or JSX. `python3 ios/Tools/generate_tokens.py` turns `delivered/tokens/*.css` into the app's tokens.
- Display text is Bricolage Grotesque (one variable file, bundled in the app with its OFL text); UI text is Figtree; ChordPro and codes are JetBrains Mono; Newsreader italic is for scripture lines only. The width axis (88%) is not applied: SwiftUI loads the file at its default width.
- The app icon is `AppIcon.png`, rendered from `delivered/assets/app-icon-square.svg` (the zip has no 1,024-pixel picture).
- Icons are Lucide stand-ins for SF Symbols; the app uses the SF Symbol.
- The component gallery (Design system) is not in Settings; it shows only when a run is launched with `-peDesignSystem 1`, which the accessibility tests do.
- `delivered/uploads/` holds a Shutterstock preview with its watermark: a reference the team worked from, not a licensed asset. Do not use it in the app or marketing.
- No keys, tokens, passwords or email addresses are in any text file of the zip.

## Updating

When the team sends a new version, replace `delivered/` with the new zip's contents as a whole, then update the source lines above.
