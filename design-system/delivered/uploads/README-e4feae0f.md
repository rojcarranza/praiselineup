# Jubal

Jubal is the new name of Play Skillfully (before that, Praise Everywhere): a native iPhone and iPad app for musicians. **Practise the exact set, in its key and tempo, then play it from an offline stage view.** It works three ways, picked at sign-up and changeable later:

- **Just me**: your own songs, keys, notes and practice set. No team, no schedule.
- **Band**: setlists, gigs, rehearsals, soundcheck notes.
- **Church**: a worship team: Sunday setlists, the rota, announcements, devotions and prayer.

The name is a person. Jubal "was the father of all who play the lyre and the pipe" (Genesis 4:21): the first musician, named for everyone who plays, which is also the line under the mark: **Play skillfully.** It comes from Psalm 33:3, "Sing to him a new song; play skillfully, and shout for joy.", and the brand is organised around that verse's three verbs. The faith side stays subtle: no verse on the welcome screen; scripture, devotions and prayer only inside a church group.

This system builds on the Play Skillfully design system (the same tokens, the same 35 components) and changes what the brand needs: the name, the mark, the app icon and the display face. It is the plan for the redesign, not a record of the shipped app: the iOS app still shows Play Skillfully until the rename lands.

## What changed from Play Skillfully

| | Play Skillfully | Jubal |
|---|---|---|
| Name | Play Skillfully (Psalm 33:3) | Jubal (Genesis 4:21) |
| Line | "play skillfully, and shout for joy" | For all who play. |
| Mark | sound hole, five strings fanning out, orange note | a lyre: bowl, two arms past the yoke, five strings |
| App icon | green, strings and note | cream lyre with volt strings on `green-600` |
| Display face | Bricolage Grotesque 800, condensed | Newsreader Medium, optical size 48 |
| UI face | Figtree | Figtree (unchanged) |
| Scripture | Newsreader italic | Newsreader italic (unchanged) |
| Mono | JetBrains Mono | JetBrains Mono (unchanged) |
| Colour | Evergreen, linen, volt, shout | unchanged; `brand-*` aliases added |
| Plus | Play Skillfully Plus | Jubal Plus |
| Store name | Play Skillfully: Chord Charts | Jubal: Chord Charts & Setlists |

Bricolage Grotesque retires. One serif for the wordmark, the display titles and scripture gives the app one voice; it is already bundled in the iOS app, so the display change costs no new font file. Figtree stays for every UI label because Dynamic Type sizes are tuned to it.

## Sources

- GitHub: https://github.com/rojcarranza/play-skillfully (branch `main`). `VISION.md` (what the app accepts and resists), `docs/DESIGN-BRIEF.md`, `docs/PRD.md` sections 6.2, 7 and 9, `design-system/delivered/` (the Play Skillfully system this one builds on) and the SwiftUI app in `ios/`, whose `DesignSystem/Tokens` and `DesignSystem/Fonts` folders hold the shipped tokens and the font files copied into `fonts/` here.
- Brand decisions for Jubal: the lyre, the line, Newsreader as the brand face, the store name and "Jubal Plus" were agreed in the rename planning. The rename of code, repositories, backend and database is a separate checklist and does not change this system.

## Products

One product: the **iOS / iPadOS app** (SwiftUI). Android comes later. There is no website yet; when one comes it uses this system's web components.

### Who is using it

A person starts as Just me, a band or a church team and can add groups later. The first and fourth tabs follow who is using the app:

- Just me: Practice · Library · Tools · Groups
- One band: Gigs · Library · Tools · Band
- One church: Sunday · Library · Tools · Team
- Two or more groups: Lineup · Library · Tools · Groups

A date's songs are its **setlist**, in churches too. Library holds every song the person can see with a tag per group. Jubal Plus is one purchase (unlimited own songs, iPhone and iPad sync); churches and joining stay free.

## CONTENT FUNDAMENTALS

Warm and plain. Jubal sounds like a good band leader: clear, upbeat, never hype. The brand moments (welcome headline, large titles) may be big; everything else is calm.

- **Voice:** second person ("You're ready for Sunday"), the team as "your team". The app never says "I". Leaders are named ("From Anna"), not "Admin".
- **Plain and short:** one idea per sentence, everyday words. "Capo 2: play G shapes, sounds in A". "Showing the setlist saved on this iPhone." No "sync", "parameters" or "transposition" in UI.
- **Casing:** sentence case everywhere: buttons ("Start stage mode"), titles ("This Sunday"), sheets ("Add song"). Song titles keep their own case. Overlines are uppercase with `tracking-overline`: "SUNDAY 8 NOVEMBER", "VERSE 1".
- **The name:** Jubal, always with a capital J, never "JUBAL" in running text and never "the Jubal app" where "Jubal" will do. Home-screen name: Jubal. Store listing: "Jubal: Chord Charts & Setlists". The paid tier is **Jubal Plus**.
- **The line:** "For all who play." appears under the mark on the welcome screen and in the store listing. It is not a slogan to repeat inside the app. The welcome promise is "Your songs, in your key, ready to play."
- **Calm states:** offline is normal, never an error: "Offline. Showing the setlist saved on this iPhone." Empty states point somewhere useful: "No songs yet. The 30 starter hymns are ready to use."
- **No gamification:** no streaks, scores, leaderboards, confetti or exclamation marks in system copy. "3 of 5 ready", never "60% complete!".
- **Faith language** only inside a church group, with no verse on Welcome. Psalm 33:3 appears in full once, at the foot of a church group's Team feed; bands and Just me never see scripture. It belongs to people (devotions, prayer requests, scripture in italic Newsreader), not to UI chrome. Band and Just me copy never assumes faith. "Pray" and "Praying · 6", never "Like".
- **Group words:** every date's songs are a setlist. Church says service, run-through, Sunday, Team. Band says gig, rehearsal, load-in, sets, Band. Just me says Practice. Two or more groups: Lineup and Groups.
- **Say what the app is:** "Charts, a click and a stage view that works without Wi-Fi." Not a lessons app.
- **Emoji:** not used in UI. People may type them in posts.
- **Numbers:** keys as letters with real accidentals (B♭, F♯), tempo as "72 BPM", time as "3/4". Dates day-first: "Sun 8 Nov", "Sunday 8 November".
- **Spelling:** "practise" (verb), "practice" (noun).
- **Sample content:** only public-domain songs, the invented Riverside Church team and the invented band The Wanderers (Anna, Daniel, Ruth, Sam, Esther). Never real copyrighted songs.

## VISUAL FOUNDATIONS

- **Mood:** morning light on a green field: linen grounds and evergreen ink, electric lime on dark, one hit of orange for loud moments. Energetic but legible from a music stand.
- **Colour:** the Evergreen ramp `green-50…950` stays. `brand-green` (= `green-600`) is the interactive accent and the app icon ground; `brand-ink` (= `green-800`) is the mark's frame on light; `brand-cream` (= `linen-25`) is the mark on dark; `brand-string` (= `sprout-400`, volt) is the strings on dark and the chord colour in stage mode. `shout-*` (aliases `live`, `live-soft`) stays for live moments only: count-in, recording, now playing. `dawn-*` gold is for notes in charts and announcements. Linen neutrals carry a faint green cast; Night is a green-black, never #000. Group tags: church `group-church`, band `group-band`, mine and starter `group-mine`. Offline is neutral; red only for destructive actions.
- **Type:** Display is **Newsreader Medium** (`font-display`, weight 500, optical size 48, `tracking-display` -0.01em) for the wordmark, large titles, song titles and the welcome headline: the styles `display-xl` to `display-s`. UI text is **Figtree** at iOS Dynamic Type sizes (`title1` to `caption2`). Newsreader italic for scripture (`scripture`) and the tagline. **JetBrains Mono** only for ChordPro text and codes (`mono`). All are free under the SIL Open Font License; the files in `fonts/` are the ones the iOS app bundles. Chords: Figtree bold at 92% of lyric size (`chord-scale`) in `chord`, above their syllable; stage mode lyrics at `chart-stage-size`.
- **Spacing:** `space-1…12` = 2/4/6/8/12/16/20/24/32/40/48/64. `screen-margin` 16 on iPhone, `screen-margin-ipad` 24. Rows `row-height` 52. Hit targets `hit-min` 44, `hit-stage` 64.
- **Corners:** `radius-control` 14, `radius-card` 20 for cards and list groups, `radius-sheet` 28, `radius-pill` for every button, the tab bar and the dock. No sharp corners except chart text areas.
- **Cards:** `surface-card` on linen, `radius-card`, `shadow-card`, no borders. `tint` cards for helper notes such as the capo explanation. Pinned announcements get a 1.5px `dawn-500` inner outline. No left-border accent cards.
- **Backgrounds:** flat linen (`bg-app`). No gradients, textures or photos in UI. The only full-bleed colours are the `green-950` welcome screen (cream lyre, volt strings, lime headline) and the night stage mode.
- **Imagery:** none in v1. Avatars are initials on soft tints.
- **Transparency and blur:** only for floating controls over content: the tab bar, the song dock and the metronome bar use `surface-glass` with `blur-glass`. Sheets are opaque over a green-black scrim.
- **Shadows:** `shadow-xs` for list groups, `shadow-card` for cards, `shadow-raised` for floating glass, `shadow-sheet` upward for sheets, `shadow-accent` under filled primary buttons only.
- **Motion:** calm. `ease-out` 220ms for most transitions, sheets 360ms. `ease-spring` only for the ready check and the switch thumb. Beat lights snap on and fade 160ms. Auto-scroll is linear and slow. No bounces, no parallax.
- **Press:** touch-first. Press scales 0.97 (buttons) or 0.985 (cards); filled buttons darken to `accent-pressed`; others dim to 70%. Rows highlight with `surface-sunken`.
- **Dark mode:** every alias is redefined for the dark theme. Stage mode is always dark unless the person chooses light.
- **Layout:** large-title nav bars that scroll with content; floating glass tab bar 22px above the bottom; song screens float a dock at the bottom and never pin a header so the chart has the room.

## ICONOGRAPHY

- The app uses **SF Symbols** natively. SF Symbols cannot ship on the web, so this system uses **Lucide** (`lucide-static` 0.460.0, ISC) as the closest match: 2px rounded outlines, similar metaphors. The files are in `components/icons/` and the `Icon` component loads them from there. **This is a substitution**: in SwiftUI use the matching SF Symbol.
- **Metronome** is not in Lucide; it comes from Tabler Icons (MIT), `components/icons/metronome.svg`. In SwiftUI use the `metronome` SF Symbol.
- Use the `Icon` component (CSS mask, tints with `currentColor`). Sizes: 20 in rows and buttons, 23 or 24 in tab bars, 12 to 14 in badges.
- Core set: sun (Sunday), library-big (Library), audio-lines (Tools), users (Team), metronome, guitar, mic-vocal (lyrics only), type (display), music-2, play, pause, check, hand-heart (pray), book-open (devotion), megaphone (announcement), cloud-off (offline), repeat-2, calendar, bell, chevron-left, chevron-right, plus, minus, x, ellipsis.
- No emoji or unicode glyphs as icons, except real accidentals ♯ ♭ in key names and × for muted strings in chord diagrams.
- Chord diagrams are drawn by `ChordDiagram` from data.

## THE MARK

- **The lyre.** A bowl, two arms that rise past the yoke, five strings. It is the instrument Jubal is named for, drawn with the same 2px-at-24 outline weight as the icons so it sits in a row with them. The five strings are the one shape the mark, the app icon, the cover and the stage chart's chord lines share.
- **Files** in `assets/Logos/`: `jubal-mark.svg` and `jubal-mark-reversed.svg` (mark only), `jubal-wordmark.svg` and `jubal-wordmark-reversed.svg` (Newsreader Medium outlined to paths, no font needed), `jubal-lockup.svg` and `jubal-lockup-reversed.svg` (mark beside the word), `app-icon.svg`, `app-icon-square.svg` (for Xcode's icon set), `app-icon-dark.svg`, `app-icon-tinted.svg` and `app-icon-1024.png`. The two unchosen icon variants are in `assets/Logo explorations/`.
- **Inks:** on linen and white, frame `green-800` and strings `green-500`, word `linen-900`. On `green-600`, `green-950` and night, frame and word `linen-25`, strings `sprout-400`. The strings are always lighter than the frame.
- **App icon:** the cream lyre with volt strings on `green-600`, square file `app-icon-square.svg`; iOS rounds it. The dark icon is the same lyre on `green-950`. Keep the lyre at the same size and position in every variant.
- **Clear space:** three times the yoke's stroke around the mark. Minimum sizes: mark 20pt, lockup 24pt tall. Never stretch, outline, add a gradient or a shadow, or set the word in another face.
- **The retired idea:** the Play Skillfully note (an orange middle string ending in a note head) is kept as exploration C. It read as a tuning fork at 60px and is not used.

## Index

- `tokens.json`: every colour (light and dark), type style, spacing, radius, shadow and chart token, each with a usage note; the page compiles `tokens.css` from it
- `fonts/`: Newsreader Medium, Italic and Medium Italic, Figtree Regular to Bold, JetBrains Mono Medium, with their OFL texts: the files the iOS app ships
- `assets/Logos/`: marks, wordmarks, lockups and app icons; `assets/Logo explorations/`: the two unchosen icons
- `components/`: 35 React components in `bundle.js` (global `Jubal`), `bundle.css` (text styles and motion the tokens have no place for), `index.d.ts`, one `README.md` and one live `preview.html` per component, `icons/` (Lucide and the Tabler metronome), `lib/` (React 18.3.1)
- `components/Cover/preview.html`: the cover

## Components

The Play Skillfully set, unchanged in behaviour, renamed in its words (Jubal Plus, Jubal in the welcome screen). Display titles now set in Newsreader through `type-display-*`.

- **Core:** Icon, Button, IconButton, Badge, Card, Avatar
- **Forms:** Switch, SegmentedControl, TextField, SearchField, Stepper
- **Lists:** ListGroup, ListRow, SongRow
- **Navigation:** NavBar, TabBar, Sheet
- **Music:** ChordChart, ChordDiagram, KeyPicker, BeatLights, MetronomeBar, TempoPanel, ReadyCheck
- **Feedback:** Banner, ProgressRing
- **Feed:** PostCard
- **Groups:** ChoiceCard, GroupTag, GroupChips, DateRow, SetHeader, FreeSongsMeter, PlusSheet, LeaveSheet

### Not in this system yet

- The iPhone and iPad UI kits (click-through screens) are not re-skinned: they stay in the Play Skillfully package until the redesign screens are drawn here with the lyre, the new welcome screen and Newsreader titles.
- A trademark and App Store name search for "Jubal" has not been done.
- The code rename (project, bundle id, repositories, backend, database) is a separate checklist.
