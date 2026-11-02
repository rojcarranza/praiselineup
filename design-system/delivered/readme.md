# Play Skillfully Design System

Play Skillfully (formerly Praise Everywhere) is a native iPhone and iPad app for musicians: **practise the exact set, in its key and tempo, then play it from an offline stage view.** It works three ways, picked at sign-up and switchable in Settings:

- **Just me** — your own songs, keys, notes and practice set. No team, no schedule.
- **Church** — a worship team: Sunday lineups, rota, announcements, devotions and prayer.
- **Band** — a band outside church: setlists, gigs, soundcheck notes.

The name comes from Psalm 33:3 ("play skillfully, and shout for joy"). The faith side is **subtle everywhere**: the verse appears once on the welcome screen, and devotions and prayer exist only in Church mode. Brand direction from the owner: keep the green, add energy; joyful and loud.

The previous Praise Everywhere logo, palette and readme are archived in `archive/praise-everywhere/`.

## Sources

- GitHub: https://github.com/rojcarranza/play-skillfully (branch `main`). The current source of truth: `docs/DESIGN-BRIEF.md` (what to deliver), `docs/PRD.md` sections 6.2, 7 and 9 (screens 1–34, flows, words per group), `docs/redesign/wireframe.html` (direction B structure), and the SwiftUI app in `ios/`. Explore it for any screen not drawn here.

- GitHub: https://github.com/rojcarranza/praise-everywhere (branch `main`). It holds only `docs/PRD.md` and `docs/TECH-SPEC.md`; no app code or visual design exists yet. Read the PRD section 7 ("Screens and flows") before designing new screens; it lists all 23 v1 screens, their states and the sample content.
- Everything visual here (palette, type, logo, components, screens) was created from scratch for this design system, informed by the PRD's design principles (7.1) and Apple's HIG.

## Products

One product: the **iOS / iPadOS app** (SwiftUI). Android comes later. There is no website. UI kit: `ui_kits/ios/`.

### Who is using it (direction B)

There are no modes to switch: a person starts as Just me, a band or a church team and can add more groups later (Groups tab, Settings → Groups). The first and fourth tabs follow who is using the app (PRD 7.2):

- Just me: Practice · Library · Tools · Groups
- One band: Gigs · Library · Tools · Band
- One church: Sunday · Library · Tools · Team
- Two or more groups: Lineup · Library · Tools · Groups

A date's songs are its **setlist**, in churches too. Library holds every song the person can see with a tag per group. Adding your song to a group gives the group its own copy. Plus is one $14.99 purchase (unlimited own songs, iPhone/iPad sync); churches and joining stay free. In the UI kit, `window.PE.mode()` returns the current "who is using it" and the host's **Who is using it** switch changes it.

### UX decisions that differ from the PRD

The owner invited challenges to the prescribed UX. These are reflected in the UI kit:

1. **Four tabs, not five.** Sunday, Library, Tools, Team. Settings moves behind the avatar in the Sunday nav bar (iOS convention; it is rarely visited).
2. **No separate Practice tab.** The PRD's practice list duplicated the lineup. Each lineup song opens straight into the practice-ready song chart (key, capo, click, ready mark), and the Sunday card shows ready progress. Tuner, metronome and own-audio player live in **Tools**.
3. **This Sunday and Lineup merged.** Home shows the lineup inline under the ready card and "Start stage mode", so the most common path is one tap.
4. **One five-button dock instead of a long toolbar.** Key, Capo, Click, Lyrics, Display. Text size, columns, fit, notes and Nashville sit in the Display sheet. The PRD's "two taps to change key" still holds.
5. **Stage mode exits by press-and-hold** ("Hold to exit"), a concrete version of the PRD's "deliberate gesture". Tap the right 70% for next song, left 30% for previous.
6. **Ready is a personal toggle with a spring check**, never a score (matches 7.1 "warm, plain words").

## CONTENT FUNDAMENTALS

Joyful and loud in the brand moments (welcome headline, big display titles), plain and calm everywhere else. Copy should sound like a good band leader: clear, upbeat, never hype.

- **Voice:** second person ("You're ready for Sunday"), with the team as "your team". The app never says "I". Leaders are named ("From Anna"), not "Admin".
- **Plain and short:** one idea per sentence, everyday words. "Capo 2: play G shapes, sounds in A". "Showing charts saved on this iPhone." Avoid jargon such as "sync", "parameters", "transposition" in UI.
- **Casing:** Sentence case everywhere: buttons ("Start stage mode", "Mark ready"), titles ("This Sunday"), sheets ("Add song"). Song titles keep their own title case. Overlines (eyebrows, section labels in charts) are uppercase with tracking: "SUNDAY 1 NOVEMBER", "VERSE 1".
- **Calm states:** offline is normal, never an error: "Offline. Showing the lineup saved on this iPhone." Empty states point somewhere useful: "No songs yet. The 30 starter hymns are ready to use."
- **No gamification:** no streaks, scores, leaderboards, confetti, or exclamation marks in system copy. "3 of 5 teammates ready", not "60% complete!".
- **Faith language** appears only inside a church group (PRD 7.1), plus the one Psalm 33:3 line on Welcome (owner decision). Otherwise it is subtle: it belongs to people (devotions, prayer requests, scripture in italic Newsreader) and to Church mode, not to UI chrome. Band and Just me copy never assumes faith. The app says "Pray" / "Praying · 6", never "Like".
- **Group words (PRD 7.7):** every date's songs are a setlist. Church says service, run-through, Sunday, Team. Band says gig, rehearsal, load-in, sets, Band. Just me says Practice. Two or more groups: Lineup and Groups.
- **Say what the app is** (PRD risk 12): "Charts, a click and a stage view that works without Wi-Fi." It is not a lessons app.
- **Home-screen name:** "Play Skillfully" (owner decision; iOS may show "Play Skillf…").
- **Emoji:** not used in UI. Users may type them in posts.
- **Numbers:** keys as letters with real accidentals (B♭, F♯), tempo as "72 BPM", time as "3/4". Dates as "Sun 1 Nov" / "Sunday 1 November" (EU owner, day-first).
- **British/international spelling** for verbs like "practise" in UI copy is fine; the PRD mixes; pick "practise" (verb) and "practice" (noun) and stay consistent.
- Sample content: only public-domain songs, the invented Riverside Church team and the invented band The Fieldnotes (Anna, Daniel, Ruth, Mark, Esther). Never real copyrighted songs.

## VISUAL FOUNDATIONS

- **Mood:** morning light on a green field, turned up: linen backgrounds and evergreen ink, with electric lime on dark and a hit of orange for the loud moments. Energetic but still legible from a music stand.
- **Colour:** the original Evergreen ramp (`--green-50…950`) stays: `--green-600` is the interactive accent, `--green-800` the brand ink, `--green-950` the welcome background. `--string-green` (#12AE54) is the bright green of the logo strings only. Volt lime (`--sprout-*` / `--volt`) replaces green on dark surfaces and is the chord colour in stage mode. **Shout orange** (`--shout-*`, aliases `--live`, `--live-soft`) is used sparingly for live/loud moments: the logo's note, count-in, recording, "now playing". Dawn gold (`--dawn-*`) stays reserved for notes in charts and announcements. Linen neutrals have a faint green cast; Night is a green-black, never #000. **Group tags:** church green (`--group-church`), band gold (`--group-band`), mine/starter neutral (`--group-mine`). Offline is neutral; red only for destructive.
- **Type:** Display is **Bricolage Grotesque** (800/700, `font-stretch: 88%`, tracking `--tracking-display` -0.02em) for large titles, song titles and the welcome headline. UI text is **Figtree** at iOS Dynamic Type sizes. **Newsreader** italic only for scripture lines (`--font-serif`). Mono (JetBrains Mono) only for ChordPro text and codes. All are free under the SIL Open Font License: bundle the files in `fonts/` with the iOS app (add them to the Xcode target and list them under `UIAppFonts`) and keep the OFL text with them. Use `Font.custom("Figtree", size:, relativeTo: .body)` so Dynamic Type still scales. Chords: bold sans at 92% of lyric size in `--chord`, above their syllable.
- **Spacing:** 2/4/6/8/12/16/20/24/32/40/48/64. 16px screen margins on iPhone, 24 on iPad. Rows 52px. Hit targets 44 minimum, 64 in stage mode.
- **Corners:** 14 controls, 20 cards and list groups, 28 sheets, capsules for every button, tab bar and dock. No sharp corners anywhere except chart text areas.
- **Cards:** white (`--surface-card`) on linen, 20px radius, very soft green-tinted shadow (`--shadow-card`), no borders. `tint` cards (pale green, flat) for helper notes like the capo explanation. Pinned announcements get a 1.5px dawn-gold inner outline. No left-border accent cards.
- **Backgrounds:** flat linen. No gradients, no textures, no photos in UI. The only full-bleed colour is the deep green welcome screen (lime headline) and the night stage mode.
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
- **Logo:** an acoustic sound hole with five strings leaving it; past the bridge the strings fan out like sound lines (the shout), and the orange middle string becomes an eighth note (the song). Files: `assets/logo.svg` (lockup, light), `logo-reversed.svg` (lockup on dark), `logo-mark.svg` / `logo-mark-reversed.svg` (mark only), `app-icon.svg` (rounded) and `app-icon-square.svg` (square, for Xcode's icon set). The wordmark is Bricolage Grotesque ExtraBold outlined to paths, so the files need no fonts. Keep the middle string orange and the others green (lime on dark). Explorations: `guidelines/Play Skillfully Logo Options.html` (chosen: 5a).

## Index

- `styles.css` — entry point (imports only)
- `tokens/` — `fonts.css`, `colors.css` (incl. dark theme), `typography.css`, `spacing.css` (spacing, radii, shadows, motion), `base.css`
- `fonts/` — Bricolage Grotesque (variable ttf + OFL), Figtree, Newsreader (roman + italic), JetBrains Mono, Caveat Brush (archived logo only)
- `assets/` — logo lockups, marks, app icons, metronome icon
- `archive/praise-everywhere/` — previous brand (logo, palette, readme)
- `guidelines/` — foundation specimen cards (Colors, Type, Spacing, Brand)
- `components/` — React primitives, each with `.jsx`, `.d.ts`, `.prompt.md` and one card per folder
- `ui_kits/ios/` — click-through iPhone app (`index.html`) and iPad (`ipad.html`) for direction B, with a "Who is using it" switch; its README maps screens to PRD numbers 1–34
- `uploads/` — owner's wireframe captures from `docs/redesign/` (reference only)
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
- **groups:** ChoiceCard, GroupTag, GroupChips, DateRow, SetHeader, FreeSongsMeter, PlusSheet, LeaveSheet

### Intentional additions
- **Icon** — wrapper for the Lucide stand-in for SF Symbols.
- **ChordChart / ChordDiagram / KeyPicker / BeatLights / MetronomeBar / ReadyCheck** — product-specific primitives the PRD requires on every song screen.
