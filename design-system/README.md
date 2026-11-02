# Praise Everywhere design system

The design team's design system for the Praise Everywhere iPhone and iPad app. Everything in [`delivered/`](delivered/) is exactly as the team delivered it; this README is the only file added.

- Source: `Praise Everywhere Design System.zip`, received 28 October 2026 (188 files, 2.2 MB unpacked).
- Zip SHA-256: `02183ea14ebf1f87be0564e7251a9bf5a53686d18b364018221da402a563c2ac`
- Start with the team's own guide, [`delivered/readme.md`](delivered/readme.md): brand, voice, visual rules, iconography and the UX decisions that differ from the [PRD](../docs/PRD.md).

**Rebrand, 2 November 2026.** The app is now Play Skillfully, for a solo player, a band or a church team. The team is asked to redesign on top of this system: [`docs/DESIGN-BRIEF.md`](../docs/DESIGN-BRIEF.md) says what to deliver. Until the new zip arrives, `delivered/` stays as it is, including the Praise Everywhere logo and the screen map in `delivered/github.md`, which predates PRD screens 24 to 34.

The delivered files sit one folder down because the team's `readme.md` and this `README.md` would be the same file on macOS.

## What it contains

| Area | Where | What |
|---|---|---|
| Tokens | [`delivered/styles.css`](delivered/styles.css), [`delivered/tokens/`](delivered/tokens/) | CSS custom properties. `colors.css` (Evergreen, Sprout, Linen, Night and Dawn ramps, semantic aliases, dark theme under `[data-theme="dark"]`), `typography.css` (display and iOS text styles, chart type), `spacing.css` (spacing, radii, shadows, motion), `fonts.css`, `base.css`. `styles.css` imports them all. |
| Fonts | [`delivered/fonts/`](delivered/fonts/) | Newsreader (roman and italic), Figtree, JetBrains Mono and Caveat Brush as variable `.woff2`, all SIL Open Font License. |
| Brand assets | [`delivered/assets/`](delivered/assets/) | `logo.svg`, `logo-reversed.svg`, `app-icon.svg`, `icons/metronome.svg` (Tabler). |
| Guidelines | [`delivered/guidelines/`](delivered/guidelines/) | 21 specimen cards (`*.card.html`) for colours, type, spacing, radii, shadows, motion, hit targets, logo, icons and voice, plus `Logo Explorations.html`. |
| Components | [`delivered/components/`](delivered/components/) | 27 React reference components in seven groups: core, forms, lists, navigation, music, feedback, feed. Each has `.jsx` (reference code), `.d.ts` (props), `.prompt.md` (when and how to use it); each group has one `*.card.html` showing them. |
| Screens | [`delivered/ui_kits/ios/`](delivered/ui_kits/ios/) | Click-through iPhone and iPad mock of the app: `index.html` (Device switch), `ipad.html`, one `*Screen.jsx` per area, `data.js` sample content. Its [README](delivered/ui_kits/ios/README.md) maps each screen to PRD section 7.3 and lists screens not drawn yet. |
| Mocks and references | [`delivered/screenshots/`](delivered/screenshots/), [`delivered/uploads/`](delivered/uploads/) | 33 captures of screens, logo and icon iterations; 4 reference images the team worked from. |
| Tooling | `delivered/` root | `SKILL.md` (lets an AI assistant use the system), `github.md` (screen-to-PRD map from the team's last sync), `_ds_manifest.json` and `_ds_bundle.js` (component index and compiled bundle for the design tool), `_adherence.oxlintrc.json` (lint rules that push code toward tokens), `thumbnail.html` and `.thumbnail`. |

## Viewing it

- Guidelines cards and `thumbnail.html` open in any browser, offline.
- Component cards and the `ui_kits/ios` mock load React, ReactDOM, Babel and Lucide icons from unpkg.com, so they need an internet connection. `Logo Explorations.html` loads its fonts from Google Fonts.

## Notes for the iOS build

- The tokens and components are web references. The SwiftUI app re-creates them; it does not ship the CSS or JSX.
- Icons are Lucide stand-ins for SF Symbols. Use the matching SF Symbol in SwiftUI (the team's readme says so).
- The team's readme says to bundle the fonts with "the OFL licence text"; the zip has no licence files, so the app build must add them.
- The team's readme says UI text is Figtree in the app, while `tokens/fonts.css` and the UI text styles card call Figtree the web fallback for SF Pro. The build plan should settle which one the app uses.

## Flags from the import

- No secrets: no keys, tokens, passwords, private keys or email addresses in any text file.
- Nothing very large: the biggest file is 393 KB (`uploads/pasted-1793168843007-0.png`).
- `uploads/pasted-1793168843007-0.png` is a Shutterstock preview with its watermark: a reference the team worked from, not a licensed asset. Do not use it in the app or marketing.
- `screenshots/01-drums.png` to `04-drums.png` are one blank picture four times, `02-logos2.png` is blank, and `01-drums3.png` repeats `01-drums2.png`.

## Updating

When the team sends a new version, replace `delivered/` with the new zip's contents as a whole, then update the source lines and this index.
