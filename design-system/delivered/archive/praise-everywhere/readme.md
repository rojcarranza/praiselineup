# Praise Everywhere Design System

Praise Everywhere is a native iPhone and iPad app for small church worship teams: **practise this Sunday's exact lineup, in its key and tempo, together.** Leaders build a lineup, musicians practise each song with the chart in the set key and a click at the set tempo, everyone marks songs ready, and on Sunday the team plays from an offline stage view. A team-only feed carries announcements, devotions and prayer requests. Free for every church in v1.

Brand direction from the owner: a **green, "new life" feel** for worshipping the Lord.

## Sources

- GitHub: https://github.com/rojcarranza/praise-everywhere (branch `main`). It holds only `docs/PRD.md` and `docs/TECH-SPEC.md`; no app code or visual design exists yet. Read the PRD section 7 ("Screens and flows") before designing new screens; it lists all 23 v1 screens, their states and the sample content.
- Everything visual here (palette, type, logo, components, screens) was created from scratch for this design system, informed by the PRD's design principles (7.1) and Apple's HIG.

## Products

One product: the **iOS / iPadOS app** (SwiftUI). Android comes later. There is no website. UI kit: `ui_kits/ios/`.

### UX decisions that differ from the PRD

The owner invited challenges to the prescribed UX. These are reflected in the UI kit:

1. **Four tabs, not five.** Sunday, Library, Tools, Team. Settings moves behind the avatar in the Sunday nav bar (iOS convention; it is rarely visited).
2. **No separate Practice tab.** The PRD's practice list duplicated the lineup. Each lineup song opens straight into the practice-ready song chart (key, capo, click, ready mark), and the Sunday card shows ready progress. Tuner, metronome and own-audio player live in **Tools**.
3. **This Sunday and Lineup merged.** Home shows the lineup inline under the ready card and "Start stage mode", so the most common path is one tap.
4. **One five-button dock instead of a long toolbar.** Key, Capo, Click, Lyrics, Display. Text size, columns, fit, notes and Nashville sit in the Display sheet. The PRD's "two taps to change key" still holds.
5. **Stage mode exits by press-and-hold** ("Hold to exit"), a concrete version of the PRD's "deliberate gesture". Tap the right 70% for next song, left 30% for previous.
6. **Ready is a personal toggle with a spring check**, never a score (matches 7.1 "warm, plain words").

## CONTENT FUNDAMENTALS

The PRD sets the tone: "Warm, plain words." Copy should sound like a kind, organised worship leader, not like software.

- **Voice:** second person ("You're ready for Sunday"), with the team as "your team". The app never says "I". Leaders are named ("From Anna"), not "Admin".
- **Plain and short:** one idea per sentence, everyday words. "Capo 2: play G shapes, sounds in A". "Showing charts saved on this iPhone." Avoid jargon such as "sync", "parameters", "transposition" in UI.
- **Casing:** Sentence case everywhere: buttons ("Start stage mode", "Mark ready"), titles ("This Sunday"), sheets ("Add song"). Song titles keep their own title case. Overlines (eyebrows, section labels in charts) are uppercase with tracking: "SUNDAY 1 NOVEMBER", "VERSE 1".
- **Calm states:** offline is normal, never an error: "Offline. Showing the lineup saved on this iPhone." Empty states point somewhere useful: "No songs yet. The 30 starter hymns are ready to use."
- **No gamification:** no streaks, scores, leaderboards, confetti, or exclamation marks in system copy. "3 of 5 teammates ready", not "60% complete!".
- **Faith language** belongs to people (devotions, prayer requests, scripture quotes in italic Newsreader), not to UI chrome. The app says "Pray" / "Praying · 6", never "Like".
- **Emoji:** not used in UI. Users may type them in posts.
- **Numbers:** keys as letters with real accidentals (B♭, F♯), tempo as "72 BPM", time as "3/4". Dates as "Sun 1 Nov" / "Sunday 1 November" (EU owner, day-first).
- **British/international spelling** for verbs like "practise" in UI copy is fine; the PRD mixes; pick "practise" (verb) and "practice" (noun) and stay consistent.
- Sample content: only public-domain hymns and the invented Riverside Church team (Anna, Daniel, Ruth, Mark, Esther). Never real copyrighted songs.

## VISUAL FOUNDATIONS

- **Mood:** morning light on a green field. Linen backgrounds, evergreen ink, sprout green highlights, a little dawn gold for warmth. Calm, unhurried, legible from a music stand.
- **Colour:** Evergreen ramp (`--green-50…950`), `--green-600` is the interactive accent, `--green-800` the brand ink. Sprout (`--sprout-*`) replaces evergreen on dark surfaces. Dawn gold (`--dawn-*`) is reserved for **notes in charts, announcements, personal-tempo and not-team-key warnings, and beat 1**. Linen neutrals are warm with a faint green cast; never pure grey. Night (`--night-*`) is a green-black for stage mode; never pure #000. Offline is neutral, not red. Red only for destructive and reported.
- **Type:** Brand display serif **Newsreader** (500) for large titles, song titles, welcome headline and scripture. UI text is **Figtree** at iOS Dynamic Type sizes. Mono (JetBrains Mono) only for ChordPro text and codes. All four families (Newsreader, Figtree, JetBrains Mono, Caveat Brush) are free under the SIL Open Font License: bundle the files in `fonts/` with the iOS app (add them to the Xcode target and list them under `UIAppFonts` in Info.plist) and keep the OFL licence text with them. Use `Font.custom("Figtree", size:, relativeTo: .body)` so Dynamic Type still scales. Chords: bold sans at 92% of lyric size in `--chord`, sitting above their syllable.
- **Spacing:** 2/4/6/8/12/16/20/24/32/40/48/64. 16px screen margins on iPhone, 24 on iPad. Rows 52px. Hit targets 44 minimum, 64 in stage mode.
- **Corners:** 14 controls, 20 cards and list groups, 28 sheets, capsules for every button, tab bar and dock. No sharp corners anywhere except chart text areas.
- **Cards:** white (`--surface-card`) on linen, 20px radius, very soft green-tinted shadow (`--shadow-card`), no borders. `tint` cards (pale green, flat) for helper notes like the capo explanation. Pinned announcements get a 1.5px dawn-gold inner outline. No left-border accent cards.
- **Backgrounds:** flat linen. No gradients, no textures, no photos in UI. The only full-bleed colour is the evergreen welcome screen and the night stage mode.
- **Imagery:** none in v1 (no profile photos, no album art). Avatars are initials on soft tints. If imagery is added later: warm natural light, greenery, hands on instruments; no stock "worship concert" haze.
- **Transparency & blur:** only for floating controls over content: the tab bar, the song dock and the metronome bar use `--surface-glass` + `--blur-glass` (Liquid Glass feel). Sheets are opaque with a green-black scrim.
- **Shadows:** `xs` for list groups, `card` for cards, `raised` for floating glass, `sheet` upward for sheets, `accent` (green glow) under filled primary buttons only.
- **Motion:** calm. `--ease-out` 220ms for most transitions, sheets slide 360ms. `--ease-spring` only for the ready check and switch thumb. Beat lights snap on instantly and fade 160ms so the eye follows the sound. Auto-scroll is linear and slow. No bounces on navigation, no parallax.
- **Hover/press:** touch-first. Press = scale 0.97 (buttons) or 0.985 (cards) + filled buttons darken to `--accent-pressed`; other buttons dim to 70%. Rows highlight with `--surface-sunken`. On web/iPad pointer: links darken to `--accent-hover`.
- **Dark mode:** every alias is redefined under `[data-theme="dark"]`. Stage mode is always wrapped in it unless the person chooses light.
- **Layout:** large-title nav bars that scroll with content; floating glass tab bar 22px above the bottom; song screens float a dock at the bottom and never pin a header so the chart has the room.

## ICONOGRAPHY

- The app will use **SF Symbols** natively (PRD 7.1). SF Symbols cannot be shipped on the web, so this system uses **Lucide** (`lucide-static@0.460.0` from unpkg) as the closest match: 2px rounded strokes, outline style, similar metaphors. **This is a substitution** — in SwiftUI use the matching SF Symbol.
- **Metronome** is not in Lucide; it comes from Tabler Icons (MIT, matching 2px outline), copied to `assets/icons/metronome.svg`. The `Icon` component maps `name="metronome"` to it automatically. In SwiftUI use the `metronome` SF Symbol.
- Use the `Icon` component (CSS-mask, tints with `currentColor`). Sizes: 20 in rows/buttons, 23–24 in tab bars, 12–14 in badges.
- Core set: sun (Sunday), library-big (Library), audio-lines (Tools), users (Team), metronome, guitar, mic-vocal (lyrics only), type (display), music-2, play/pause, check, hand-heart (pray), book-open (devotion), megaphone (announcement), cloud-off (offline), repeat-2 (repeat section), calendar, bell, chevron-left/right, plus, minus, x, ellipsis.
- No emoji, no unicode glyphs as icons. Exceptions: real music accidentals ♯ ♭ in key names, and × for muted strings in chord diagrams.
- Chord diagrams are drawn by the `ChordDiagram` component (data, not illustration).
- **Logo:** `assets/logo.svg` (evergreen), `assets/logo-reversed.svg` (on dark/green), `assets/app-icon.svg`. "Praise" hand-lettered in Caveat Brush with "EVERYWHERE" in small spaced Figtree capitals beneath, both tilted -6° and held inside a three-line music-staff ring that opens at the top right where two beamed notes rise out. Lettering is outlined to paths, so the files need no fonts. `--font-script` (Caveat Brush) is for the logo only, never UI text. At 40px and below the ring and EVERYWHERE get thin; keep the icon at 60px+ in marketing.

## Index

- `styles.css` — entry point (imports only)
- `tokens/` — `fonts.css`, `colors.css` (incl. dark theme), `typography.css`, `spacing.css` (spacing, radii, shadows, motion), `base.css`
- `fonts/` — Newsreader (roman + italic), Figtree, JetBrains Mono, variable woff2
- `assets/` — logo, reversed logo, app icon
- `guidelines/` — foundation specimen cards (Colors, Type, Spacing, Brand)
- `components/` — React primitives, each with `.jsx`, `.d.ts`, `.prompt.md` and one card per folder
- `ui_kits/ios/` — click-through iPhone app (`index.html`), see its README
- `thumbnail.html`, `SKILL.md`, `github.md`

## Components

No source component library exists, so this is a from-scratch set sized to the PRD.

- **core:** Icon, Button, IconButton, Badge, Card, Avatar
- **forms:** Switch, SegmentedControl, TextField, SearchField, Stepper
- **lists:** ListGroup, ListRow, SongRow
- **navigation:** NavBar, TabBar, Sheet
- **music:** ChordChart, ChordDiagram, KeyPicker, BeatLights, MetronomeBar, TempoPanel, ReadyCheck
- **feedback:** Banner, ProgressRing
- **feed:** PostCard

### Intentional additions
- **Icon** — wrapper for the Lucide stand-in for SF Symbols.
- **ChordChart / ChordDiagram / KeyPicker / BeatLights / MetronomeBar / ReadyCheck** — product-specific primitives the PRD requires on every song screen.
