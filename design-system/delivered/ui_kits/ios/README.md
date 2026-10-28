# Praise Everywhere iOS UI kit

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
