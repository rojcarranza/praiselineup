# Praise Lineup iOS UI kit

Carried over from the Play Skillfully design system (direction B) in https://github.com/rojcarranza/praiselineup (`design-system/delivered/ui_kits/ios/`, brief in `docs/DESIGN-BRIEF.md`), renamed to Praise Lineup: setlist-and-note mark, Newsreader display titles, faith language inside church groups only. Use the **Who is using it** switch (Just me / Band / Church / Band + church) in the left panel; **1 Welcome** walks the first run.

## Screens by PRD number
- Drawn: 1, 2, 3, 4 (valid, expired, already in), 5 (band, church), 6, 9 (sets, after the break, last song of the last set), 10 (Add to chooser, free count), 11, 15–17, 18, 20, 21, 22 (not signed in, groups, Plus), 24, 25, 26, 27, 31, 32 (Just me, two groups), 33 (only-leader state in the component), 34 (sheet states in the component).
- Not drawn yet: 7 Setlist and 8 Setlist editor as their own screens (sets appear on 26), 12 Song editor, 19 New post band kinds, 23 Owner admin, 28 Date page, 29 New date, 30 Paste chords and lyrics, plus offline / empty states for 25–27.

Click-through iPhone (402×874) and iPad landscape (1194×834) designs. `index.html` has a **Device** switch; `ipad.html` opens straight on iPad. Open `index.html`; use the left list to jump between screens. The current screen is remembered in localStorage.

Scenario switches in the left panel: **View as** Leader (Anna) or Member (Daniel), **Announcement** on/off, **Scheduled Sunday** yes/no. With no announcement, This Sunday shows whether you're scheduled.

**My part** (Chords / Drums / Vocals, also in Settings) changes what each screen shows:
- Drums: song screen docks a `TempoPanel` (big BPM, beat cells, feel, subdivision, count-in, tap, prev/next song, personal vs team tempo); lineup rows show BPM; Tools > Metronome has a This Sunday mode that loads each song's tempo; stage mode shows a locked TempoPanel (tap Adjust to change) beside a lyrics-only chart with notes.
- Vocals: lyrics only by default (Chords toggle in the dock), no capo, bigger stage text.
- `ClickHooks.jsx` — shared mock click and tap-tempo hooks.

Screens (PRD 7.3 numbers in brackets):
- `WelcomeScreen.jsx` — welcome [1] and join with code [4]
- `SundayScreen.jsx` — This Sunday + lineup merged [6, 7]
- `SongScreen.jsx` — song chart / practice song [11, 14]: Key, Capo, Click, Lyrics, Display dock; key, capo, display and chord sheets; metronome bar with auto-scroll; Mark ready
- `StageScreen.jsx` — stage mode [9], dark, tap zones, hold to exit. No metronome (too easy to hit mid-service); shows each song's stage note and line notes in gold. Two columns on iPad
- `LibraryScreen.jsx` — song list + Add song sheet [10]: Type or paste, Import ChordPro files, Combine songs
- `MergeScreen.jsx` — combine two songs: pick sections from each, reorder, choose one key (other song is transposed), live preview; saved as a new "Combined" song keeping both songs' credits
- `IPadApp.jsx` — iPad frame + sidebar layout: sidebar, list column (This Sunday or Library), song chart detail (2 columns auto); Tools, Team and Settings centered; stage mode full screen
- `ToolsScreen.jsx` — metronome [17], tuner [16], own-audio player [15]
- `TeamScreen.jsx` — feed, schedule, members, new post sheet [18–21]
- `ScheduleView.jsx` — schedule by service date with every role; your rows highlighted; leaders get Edit (assign sheet, per-role person picker, Save and notify team) and Add service; members get "Can't make it? Tell Anna" [20]
- `SettingsScreen.jsx` — settings [22]
- `App.jsx` — routing + floating tab bar; `data.js` — sample hymns, team, chord shapes

Not drawn yet: create a church [3], invite [5], lineup editor [8], song editor [12], owner admin [23].
