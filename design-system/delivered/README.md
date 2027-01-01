# Praise Lineup Design System

Praise Lineup (formerly Play Skillfully) is a native iPhone and iPad app for musicians: **practise the exact set, in its key and tempo, then play it from an offline stage view.** It works three ways, picked at sign-up:

- **Just me**: your own songs and practice set. No account, no team.
- **Band**: setlists, gigs, rehearsals.
- **Church**: a worship team: Sunday setlists, rota, announcements, devotions and prayer.

The line under the mark: **Make a joyful noise.** (Psalm 100:1). The brand itself is built on Psalm 33:3, "Sing to him a new song; play skillfully, and shout for joy.", and the brand is organised around that verse's three verbs (see Three verbs below). The name says what the app does: praise, and the lineup of songs a team brings to it. The mark draws both halves: the lineup as a setlist, and the note that breaks out of it. The faith side stays subtle: no verse on the welcome screen; scripture, devotions and prayer only inside a church group.


## Sources

- GitHub: https://github.com/rojcarranza/praiselineup (branch `main`). Explore it for anything not drawn here.
  - `design-system/delivered/`: the design system delivery this system is built from (tokens, components, guidelines, iOS UI kit).
  - `docs/DESIGN-BRIEF.md`, `docs/PRD.md` (sections 6.2, 7, 9: screens 1–34, flows, words per group), `docs/redesign/wireframe.html`, `VISION.md`.
  - `ios/PraiseLineup/DesignSystem/`: the SwiftUI app's tokens (`Tokens/DesignTokens.generated.swift`, generated from the CSS tokens by `ios/Tools/generate_tokens.py`), fonts and components.
- Uploaded files: the brand book, `tokens.json` and `design-system.json` (now at the project root), 76 icons (now in `assets/icons/`) and the font files (now in `fonts/`).

## Products

One product: the **iOS / iPadOS app** (SwiftUI). No website; Android later. UI kit: `ui_kits/ios/` (iPhone `index.html`, iPad `ipad.html`).

The tabs are **Home · Library · Tools · Groups** for everyone, and Home's icon is `house`. The pages under Home and Groups follow who is using the app (PRD 7.2):

- Just me: Practice, and Groups
- One band: Next gig, and the band's page
- One church: This Sunday, and the team's page
- Two or more groups: Home (every group's dates), and Groups

Home shows only what is next for the person, and repeats no action of another tab.

A date's songs are its **setlist**, in churches too. Library opens on the person's libraries (each group, Mine, the Songbook, and the licensed catalog for churches) with one search across all of them; each library lists its songs A to Z. Plus is one $14.99 purchase (unlimited own songs, iPhone/iPad sync); churches and joining stay free. In the UI kit, the host's **Who is using it** switch changes the mode.

## CONTENT FUNDAMENTALS

Plain and calm, like a good band leader: clear, warm, never hype. The brand moments (welcome headline, display titles) can be bigger; the words stay simple.

- **Voice:** second person ("You're ready for Sunday"), the group as "your team" / "your band". The app never says "I". Leaders are named ("From Anna"), not "Admin".
- **Plain and short:** one idea per sentence. "Capo 2: play G shapes, sounds in A." "Showing charts saved on this iPhone." Avoid "sync", "parameters", "transposition" in UI.
- **Casing:** sentence case for buttons ("Start stage mode", "Mark ready"), titles ("This Sunday") and sheets ("Add song"). Song titles keep title case. Overlines are uppercase with +6% tracking: "SUNDAY 1 NOVEMBER", "VERSE 1".
- **Calm states:** offline is normal, never an error: "Offline. Showing the setlist saved on this iPhone." Empty states point somewhere: "No songs yet. The 30 starter songs are ready to use."
- **No gamification:** no streaks, scores, confetti or exclamation marks. "3 of 5 teammates ready", not "60% complete!".
- **Faith language** only inside a church group, with no verse on Welcome. Psalm 33:3 appears in full once, at the foot of a church group's Team feed; bands and Just me never see scripture. Band and Just me copy never assumes faith. Church says "Pray" / "Praying · 6", never "Like".
- **Group words (PRD 7.7):** Church: service, run-through, This Sunday. Band: gig, rehearsal, load-in, sets, Next gig. Just me: Practice. The tabs read Home and Groups for everyone.
- **Say what the app is:** "Charts, a click and a stage view that works without Wi-Fi." Not a lessons app.
- **Emoji:** never in UI. Users may type them in posts.
- **Numbers:** keys with real accidentals (B♭, F♯), "72 BPM", "3/4". Dates day-first: "Sun 1 Nov", "Sunday 1 November".
- **Spelling:** "practise" (verb), "practice" (noun).
- **Sample content:** public-domain songs only (Amazing Grace, Wayfaring Stranger, Scarborough Fair, Be Thou My Vision). Invented people: Riverside Church led by Anna Visser; The Wanderers led by Sam Mulder; Ruth Jansen drums in both.

## Lineup as the product word

The name gives the app its noun. A **lineup** is the songs a group plays on one date, in order, each in its key and tempo. Use "lineup" where the UI used "setlist": "Lineup · 5 songs", "Lineup published", "Lineups" on Practice, "Sunday lineups" on Welcome. A band lineup can hold **sets** (Set 1, Set 2) split by a break; "set" stays for those. "Setlist" no longer appears in UI copy.

## Three verbs

Psalm 33:3 gives the brand its structure without being quoted in the UI. Use the verbs to order onboarding, store screenshots and any brand writing.

- **Sing a new song**: the Library. Adding a song, pasting a chart, the starter hymns. Linen grounds.
- **Play skillfully**: practice. The exact set in its key and tempo, the click, the ready check. Evergreen.
- **Shout for joy**: the stage. Stage mode, count-in, now playing. Volt on night, and the only place shout orange appears.

The name is the product (praise, and the lineup); the verse is the mission.

## VISUAL FOUNDATIONS

- **Mood:** native iOS, calm and legible from a music stand. Light mode has three themes (`tokens/themes.css`): Volt by day (the default; lime-white ground, volt lime fills), Fresh evergreen and Sunrise (cream ground, sun gold fills); volt lime also on dark; a little orange only for live moments.
- **Colour:** Evergreen ramp `--green-50…950`. `--green-700` is the mark ink on light, `--green-600` the interactive accent and the app icon's lines and note, `--green-950` the welcome and dark icon ground. `--accent-fill` is the fill under a label (main buttons, selected items, row icon tiles) with `--text-on-accent` on it; the light theme sets it, dark mode is volt. Volt (`--sprout-400`, `--volt`) is the strings of the reversed mark, chords on dark and the stage accent. Shout orange (`--shout-*`, `--live`) only for count-in, recording, now playing; never on the mark. Dawn gold for notes and announcements. Linen neutrals have a faint green cast; Night is green-black, never #000. Group tags: church green, band gold, mine neutral; nine user-picked looks for groups and libraries (`--look-*`), plus any color a person picks, which the app shifts until its icon reads (see `LibraryLook`). Red only for destructive: text and icons take `--danger` (red-500, and the lighter red-400 in dark mode, so it reads at 4.5:1), while a fill under white, such as a badge, is `--red-500` in both modes. Brand aliases: `--brand-green` (= green-600), `--brand-ink` (= green-800), `--brand-cream` (= linen-25), `--brand-string` (= sprout-400).
- **Type:** Display is **Newsreader Medium** (one weight, 500; tracking -0.01em), the same face as the outlined wordmark, and only for the styles `wordmark` and `display-xl` to `display-s`: large titles, song titles and the welcome headline. Bold titles inside components (choice cards, set headers, date rows, prices, big numbers) stay Figtree. UI text is **Figtree** (400/500/600/700) at iOS Dynamic Type sizes. **Newsreader Italic** for scripture (`--type-scripture`) and the tagline (`--type-tagline`). **JetBrains Mono Medium** only for ChordPro and codes. Chords: bold Figtree at 92% of lyric size in `--chord`, above their syllable. In SwiftUI use `Font.custom(name, size:, relativeTo:)` so Dynamic Type still scales.
- **Spacing:** 2/4/6/8/12/16/20/24/32/40/48/64. Screen margins 16 (iPhone), 24 (iPad). Rows 52. Hit targets 44 minimum, 64 in stage mode.
- **Corners:** 14 controls, 20 cards and list groups, 28 sheets, capsules for buttons, tab bar and dock. Only chart text areas are square.
- **Cards:** white on linen, 20px radius, soft green-tinted `--shadow-card`, no borders. `tint` cards (pale green, flat) for helper notes. Pinned announcements get a 1.5px dawn inner outline. No left-border accent cards.
- **Backgrounds:** flat linen. No gradients, textures or photos in UI; the app icon ground is the only gradient. Full-bleed colour only on the deep-green welcome and the night stage mode.
- **Imagery:** none in v1; avatars are initials on soft tints. If added later: warm natural light, hands on instruments; no stock concert haze.
- **Transparency & blur:** only for floating controls over content: tab bar, song dock, metronome bar (`--surface-glass` + `--blur-glass`). Sheets are opaque over a green-black scrim.
- **Shadows:** `xs` list groups, `card` cards, `raised` floating glass, `sheet` upward for sheets, `accent` green glow under filled primary buttons only.
- **Motion:** calm. `--ease-out` 220ms for most transitions; sheets 360ms. `--ease-spring` only for the ready check and switch thumb. Beat lights snap on and fade 160ms. Auto-scroll linear and slow. No navigation bounces, no parallax.
- **Press / hover:** touch-first. Buttons scale 0.97, cards 0.985; filled buttons darken to `--accent-pressed`, others dim to 70%. Rows highlight with `--surface-sunken`. Pointer: links darken to `--accent-hover`.
- **Dark mode:** every alias is redefined under `[data-theme="dark"]`. Stage mode is dark unless the person picks light.
- **Layout:** large-title nav bars that scroll with content; floating glass tab bar 22px above the bottom; song screens float a dock and never pin a header. iPad: sidebar (first tab, Library, Tools, each group by name) beside a songs column where Library's home lists the libraries as on iPhone, Settings behind the avatar, landscape on a music stand.

## ICONOGRAPHY

- The app uses **SF Symbols**. They can't ship on the web, so this system uses the icons of the Praise Lineup export in `assets/icons/` (84 SVGs plus the Lucide licence): **Lucide** 0.460.0 (ISC), 2px rounded outline strokes. **This is a substitution**; in SwiftUI use the matching SF Symbol.
- **Metronome** comes from Tabler Icons (MIT), `assets/icons/metronome.svg`.
- **Ukulele** and **Bass** (`assets/icons/ukulele.svg`, `bass.svg`) are drawn for PraiseLineup in the Lucide style; Lucide has no icon for either.
- Use the `Icon` component. It reads `components/core/iconData.js`, generated from `assets/icons/*.svg`, so it needs no network and tints with `currentColor`. Only those names render. Sizes: 20 in rows/buttons, 23–24 in tab bars, 12–14 in badges.
- Core set: house, library-big, audio-lines, users, metronome, guitar, mic-vocal, type, music-2, play/pause, check, hand-heart (pray), book-open (devotion), megaphone, cloud-off, repeat-2, calendar, bell, chevron-left/right, plus, minus, x, ellipsis.
- No emoji, no unicode glyphs as icons, except real accidentals ♯ ♭ and × for muted strings in chord diagrams.
- Chord diagrams are drawn by `ChordDiagram` from data.
- **Logo** (`assets/logos/`, see its README): the songbook-in-raised-hands mark, lockups and outlined wordmark (Newsreader Medium, opsz 48, outlined, so no font is needed). One ink: `green-700` on light, white on dark; lineup lines and note are cut out. The app icon is the same mark in white on a `green-400` to `green-900` gradient.

## Index

- `tokens.json`, `design-system.json`: the token source and manifest from the Praise Lineup export; `tokens/colors.css` and `tokens/typography.css` are generated from `tokens.json`
- `styles.css`: entry point (imports only)
- `tokens/`: `fonts.css`, `colors.css` (incl. dark), `typography.css`, `spacing.css` (spacing, radii, shadows, motion), `base.css`
- `fonts/`: Newsreader Medium, Italic, Medium Italic; Figtree Regular, Medium, SemiBold, Bold; JetBrains Mono Medium; OFL texts
- `assets/logos/`: mark, lockups, wordmark (both inks), app icons; `assets/icons/` (84 SVGs + Lucide licence)
- `guidelines/`: foundation cards (Brand, Colors, Type, Spacing)
- `components/`: React primitives with `.jsx`, `.d.ts`, `.prompt.md` and one card per folder
- `ui_kits/ios/`: click-through iPhone (`index.html`) and iPad (`ipad.html`); its README maps screens to PRD numbers
- `thumbnail.html`, `SKILL.md`, `github.md`

## Components

The 35 components:

- **core:** Icon, Button, IconButton, Badge, Card, Avatar
- **forms:** Switch, SegmentedControl, TextField, SearchField, Stepper
- **lists:** ListGroup, ListRow, SongRow
- **navigation:** NavBar, TabBar, Sheet
- **music:** ChordChart, ChordDiagram, KeyPicker, BeatLights, MetronomeBar, TempoPanel, ReadyCheck
- **feedback:** Banner, ProgressRing
- **feed:** PostCard
- **groups:** ChoiceCard, GroupTag, GroupChips, DateRow, SetHeader, FreeSongsMeter, PlusSheet, LeaveSheet

### Intentional additions (inherited)
- **Icon**: wrapper for the Lucide stand-in for SF Symbols.
- **ChordChart / ChordDiagram / KeyPicker / BeatLights / MetronomeBar / ReadyCheck**: product primitives every song screen needs.
