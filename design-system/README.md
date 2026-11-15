# PraiseLineup design system

The design team's design system for the PraiseLineup iPhone and iPad app. Everything in [`delivered/`](delivered/) is as the team delivered it, with one mechanical edit (and the light themes below, which are ahead of the team's delivery): Claude Design still generates the component namespace under the design system's earlier name, so every use is renamed to `PraiseLineupDesignSystem_3c8864`. This README is the only file added.

- Live design: [PraiseLineup design system in Claude Design](https://claude.ai/design/p/3c886467-97fe-4bdc-a1f1-23ff9e4c0194?via=share), the source of truth. Design and UI changes start on that page; export it and replace `delivered/` as below.
- Source: `Praise Lineup Design System_v2.zip`, exported 11 November 2026 (299 files; 276 are committed). It replaces the earlier delivery of the same day, which stays in this project's git history. It changes only the logo: the songbook-in-raised-hands mark, its lockups and wordmark, the app icons (with a new volt alternate, `app-icon-volt.svg`) and the brand pages and text that describe them; the tokens, fonts and components are unchanged. The design system has no `window.PE` helpers (now `window.PL`), no old folder or repo paths, and one "formerly named" line, in its README and SKILL.md. The zip's `uploads/` folder (duplicate fonts and pasted reference pictures: screenshots, a stock image and other artwork of unknown licence) is left out.
- Zip SHA-256: `fd2fce4cbf09ce883e3e76d55c5b628c1c9b36cd0e46409483bcf7a3a7af76ee`
- Start with the team's own guide, [`delivered/README.md`](delivered/README.md): brand, voice, visual rules, iconography and the UX decisions that differ from the [PRD](../docs/PRD.md).

The delivered files sit one folder down so that this README stays the project's own.

## Notes for the iOS build

- The tokens and components are web references. The SwiftUI app re-creates them; it does not ship the CSS or JSX. `python3 ios/Tools/generate_tokens.py` turns `delivered/tokens/*.css` into the app's tokens.
- Display text and the wordmark are Newsreader Medium (static files, bundled with their OFL texts); UI text is Figtree; ChordPro and codes are JetBrains Mono; Newsreader italic is for scripture lines only. The width axis (88%) is not applied: SwiftUI loads the file at its default width.
- The app's icons follow the light theme (see Light themes): the main icon `AppIcon.appiconset` is the volt icon (`app-icon-volt.svg` with square corners and no alpha, light and tinted pictures); `AppIconEvergreen.appiconset` is the earlier green icon (light, dark and tinted pictures, built from `app-icon-square.svg`, `app-icon-dark.svg` and `app-icon-tinted.svg`); `AppIconSunrise.appiconset` is the volt drawing with its gradient in #ffc927 to #c98d1e, reusing the volt tinted picture. All have no alpha channel. The app displays the Praise Lineup lockup and reversed versions from `delivered/assets/logos/praise-lineup-lockup.svg` and `praise-lineup-lockup-reversed.svg`.
- Icons are Lucide stand-ins for SF Symbols; the app uses the SF Symbol.
- The component gallery (Design system) is not in Settings; it shows only when a run is launched with `-plDesignSystem 1`, which the accessibility tests do.
- The generator skips italic type styles, so `type-tagline` and `type-scripture` have no `PLText` case; the app draws them with `PLFont.display(_, italic: true)`.
- No keys, tokens, passwords or email addresses are in any text file of the zip.

## Light themes

The app's light mode has three themes, as data in [`delivered/tokens/themes.css`](delivered/tokens/themes.css) and `tokens.json` (`lightThemes`): Volt by day (the default), Fresh evergreen and Sunrise. A person picks one in Settings › Appearance, and the theme sets the app icon (`--theme-icon`; iOS shows its own alert when the icon changes). `generate_tokens.py` turns each block into `DesignTokens.lightThemes`, the picker lists them from there, and `LightThemeReadabilityTests` holds every theme's text pairs at 4.5:1 and the ready mark at 3:1. To add a theme, copy a block in `themes.css`, change its `data-light-theme`, `--theme-name`, `--theme-icon` and values, add the same entry (with its `icon`) to `tokens.json`, add the icon's `<icon>.appiconset` and a `<icon>Tile.imageset` picture to `ios/PraiseLineup/Assets.xcassets` and its name to `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES` in the Xcode project (unless it is `AppIcon`, the main icon), add the theme's name with its Dutch translation to `ios/PraiseLineup/Localizable.xcstrings` (the picker draws it through `plLocalized`), and run the generator; nothing else changes. Dark mode never reads the themes. These files are ahead of the Claude Design page, which still has to be brought in line.

## Updating

When the team sends a new version, replace `delivered/` with the new zip's contents as a whole, then re-apply the light themes: restore `tokens/themes.css`, the `accent-fill` lines in `tokens/colors.css`, the `themes.css` import in `styles.css`, `tokens.json`'s `lightThemes` and the README lines about them (they are in git history under feat(ios): three light mode themes), unless the team's export already carries them; then run `python3 ios/Tools/generate_tokens.py`. Update the source lines above.
