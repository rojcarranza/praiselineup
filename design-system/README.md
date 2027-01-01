# PraiseLineup design system

The design team's design system for the PraiseLineup iPhone and iPad app.
Everything in [`delivered/`](delivered/) is as the team delivered it, with one mechanical edit (and the light themes and My part tiles below, which are ahead of the team's delivery): Claude Design still generates the component namespace under the design system's earlier name, so every use is renamed to `PraiseLineupDesignSystem_3c8864`.
This README is the only file added.

- Live design: [PraiseLineup design system in Claude Design](https://claude.ai/artifact/4atLavLEZ54F9rBxemXhqE), the source of truth.
  Design and UI changes start on that page; export it and replace `delivered/` as below.
- Source: `Praise Lineup Design System_v2.zip`, exported 11 November 2026 (299 files; 276 are committed).
  It replaces the earlier delivery of the same day, which stays in this project's git history.
  It changes only the logo: the songbook-in-raised-hands mark, its lockups and wordmark, the app icons (with a new volt alternate, `app-icon-volt.svg`) and the brand pages and text that describe them; the tokens, fonts and components are unchanged.
  The design system has no `window.PE` helpers (now `window.PL`), no old folder or repo paths, and one "formerly named" line, in its README and SKILL.md.
  The zip's `uploads/` folder (duplicate fonts and pasted reference pictures: screenshots, a stock image and other artwork of unknown licence) is left out.
- Zip SHA-256: `fd2fce4cbf09ce883e3e76d55c5b628c1c9b36cd0e46409483bcf7a3a7af76ee`
- Start with the team's own guide, [`delivered/README.md`](delivered/README.md): brand, voice, visual rules, iconography and the UX decisions that differ from the [PRD](../docs/PRD.md).

The delivered files sit one folder down so that this README stays the project's own.

## Notes for the iOS build

- The tokens and components are web references.
  The SwiftUI app re-creates them; it does not ship the CSS or JSX.
  `python3 ios/Tools/generate_tokens.py` turns `delivered/tokens/*.css` into the app's tokens.
- Display text and the wordmark are Newsreader Medium (static files, bundled with their OFL texts); UI text is Figtree; ChordPro and codes are JetBrains Mono; Newsreader italic is for scripture lines only.
  The width axis (88%) is not applied: SwiftUI loads the file at its default width.
- The app's icons follow the light theme (see Light themes): the main icon `AppIcon.appiconset` is the volt icon (`app-icon-volt.svg` with square corners and no alpha, light and tinted pictures); `AppIconEvergreen.appiconset` is the earlier green icon (light, dark and tinted pictures, built from `app-icon-square.svg`, `app-icon-dark.svg` and `app-icon-tinted.svg`); `AppIconSunrise.appiconset` is the volt drawing with its gradient in #ffc927 to #c98d1e, reusing the volt tinted picture.
  All have no alpha channel.
  The app displays the Praise Lineup lockup and reversed versions from `delivered/assets/logos/praise-lineup-lockup.svg` and `praise-lineup-lockup-reversed.svg`.
- Icons are Lucide stand-ins for SF Symbols; the app uses the SF Symbol.
- The component gallery (Design system) is not in Settings; it shows only when a run is launched with `-plDesignSystem 1`, which the accessibility tests do.
- The generator skips italic type styles, so `type-tagline` and `type-scripture` have no `PLText` case; the app draws them with `PLFont.display(_, italic: true)`.
- Chord diagrams differ from `delivered/` until the Claude Design page is updated (PLS-465, the captain's choice to build in the app first): every fret row is numbered in a column of its own left of the neck (the first row reads "fret N"), the large drawing names its strings (E A D G B E, or G C E A) under the neck with the finger key (1 index, 2 middle, 3 ring, 4 pinky) under that, a finger across strings is one bar carrying one number, and the strip shows "3fr" beside its first row and no finger numbers.
  The delivered `ChordDiagram.jsx` puts "3fr" on the lowest string, which can sit behind a dot or bar.
- Chart section names differ from `delivered/` until the Claude Design page is updated (PLS-585, the captain's choice to build in the app first): every name is a coloured tag, the name in capitals in Figtree Bold at 0.7 times the chart's text size on a block with corners of 0.3 and padding of 0.5 at the sides and 0.13 above and below (times the text size).
  The colour follows the first word: verse `look-sky`, pre (pre-chorus) `look-violet`, chorus or refrain `look-berry`, bridge `look-earth`, every other name grey (`text-secondary` block, `look-sky-glyph` letters), each as `-solid` with `-glyph` letters.
  A section that continues in the next column or page starts with the same tag in the group's `-soft` fill and `-text` colour, then the word "continued".
  A repeat row is the tag, the repeat sign and "again".
  The delivered `ChordChart.jsx` and `type-chart.card.html` still draw 0.62 times grey text.
- Draw differs from `delivered/` until the Claude Design page is updated: the design has no drawing state, and its song page keeps the dock at the bottom.
  In the app, while Draw is on where Apple's drawing tools float over the bottom of the screen (an iPad's palette, an iPhone's pen button that opens it), the dock, with the Listen strip, the click's bar or a drummer's tempo panel, moves directly under the song page's top bar, 8 points above the chart, the same 8 points it keeps under itself at the bottom, so the chart keeps its room and its fitted text size; Done puts it back.
  On an iPhone the tab bar also starts beside the pen button, or ends beside it when the button is dragged to the bottom right corner, with the bar's own 21-point margin as the gap, so all four tabs stay in sight; the tabs sit closer together while it does, and Done gives the bar its whole width back.
- Edit chart's tempo note differs from `delivered/` until the Claude Design page is updated (PLS-767 part 5, the captain's choice to build in the app first; Claude Design's standalone product is closing, so it is recorded here): for people who may change the team's chart, when the chart's tempo is more than a quarter from the recording's (half, whole or double time), a one-line `footnote` in `text-secondary` on a glass capsule (corner 16, 12 points at the sides, 6 above and below) sits under the Versions and Edit as text buttons and reads "This chart says N BPM, but the recording plays at about M BPM, so the chord light stays off.
  Check the song's tempo."
  It stands while the tempo is wrong and wraps at large text sizes.
  There is no Time chords button: every phone times a song by itself.
- A new date or group song the server refused differs from `delivered/` until the Claude Design page is updated (issue #1510, built in the app first and recorded here; the design draws neither): it takes the words and colour a refused post and church event already have.
  Home's next date card, a folded Schedule date and a Library row say "Not sent" in the danger colour, the last two as a compact danger badge, and Home's other rows end their second line with it.
  An open Schedule date, the date's page and This Sunday say "Not sent. The team has not seen this date." with the server's reason under it, and a small destructive Delete for somebody who no longer leads.
- A church event the server refused, on its own page, differs from `delivered/` until the Claude Design page is updated (issue #1572, built in the app first and recorded here): for the person who made it and no longer leads, the page shows "Delete this event" in the danger colour alone, without Edit, and its question says the event is only on this device.
- Edit chart on a song changed or removed meanwhile differs from `delivered/` until the Claude Design page is updated (issues #1485 and #1570, built in the app first and recorded here; the design draws neither): an info banner (`PLBanner`, `info` tone and icon) stands above the chart and says what happened and what Save will do.
  It reads "The team's song changed while you were editing. Saving for everyone asks which one to keep.", "This song was removed while you were editing. Saving for everyone asks whether to bring it back." or, for a song the server never held, "The song you opened is no longer in the library. Saving makes a new song."
  Save on that last one asks, in the system's alert, "This song was removed", with Save as a new song and Keep editing; when the person was leaving Edit chart it also offers a destructive Discard changes.
  For a song of a group the person cannot add songs to now, in the song editor too, the banner and the alert read "The song you opened is no longer in the library, and you cannot add songs to its group. A group's songs stay in that group.", and the alert has no Save as a new song.
- The song dock's width joins the two rules of `delivered/` (`ui_kits/ios/SongScreen.jsx`): 12 points from each side of the song's column, as on an iPhone, and on an iPad at most 500 points, centred.
  The design draws an iPad dock only in a column wider than that; upright with the Library beside the song an iPad Pro 11's column is 461 points, where the 500-point rule alone filled it edge to edge.
  The Listen strip, the click's bar, a drummer's tempo panel and Edit chart's bar take the same width.
- The song dock at the accessibility text sizes differs from `delivered/` until the Claude Design page is updated (issue #943, built in the app first and recorded here; the design draws the dock only at the default text size): the dock is a rounded rectangle with corners of 19 points instead of a capsule, and an active button's fill has corners of 14, so the first and last letters of a label that reaches the dock's ends stay off the curve.
  Values and icons share one line and the labels share the line under it; where the dock is short of room, every button gets smaller by the same factor, values, labels and the space between them alike, so every label keeps one size.
- The click's bar (`MetronomeBar`) at the accessibility text sizes differs from `delivered/` until the Claude Design page is updated (issue #1102, built in the app first and recorded here; the design draws the bar only at the default text size): the beat lights and the caption (Count-in…, the time signature and team tempo, or the practice tempo) sit under the play button and the tempo at the bar's whole width, the caption breaking only between words, and the pills (Tap tempo, Auto-scroll, Sound and Team tempo) go onto as few lines as keep each name on one line, the same number on each line where they can, sharing each line's width, with 12 points of room at their sides and 4 above and below so no letter meets the capsule's curve.
  On the song page the floating bar scrolls when it is taller than the chart, as on an iPhone turned sideways.
- The Library's filters (`GroupChips`) at the accessibility text sizes differ from `delivered/` until the Claude Design page is updated (issue #1119, built in the app first and recorded here; the design draws them only at the default text size, in a row that scrolls sideways): they go onto as few lines as keep each name on one line, the same number on each line where they can, earlier lines taking any one more, and share each line's width.
  A scrolling row hid whole filters past the column's edge, such as Songbook on an iPad with the Library beside a song.
- A drummer's tempo panel on the song page (issues #1004 and #1014): its Show chords, Sound and Display buttons sit at the panel's top right on its own card, as `TempoPanel`'s `accessory` draws them in `ui_kits/ios/SongScreen.jsx`; Sound opens the click's sound and band, which the kit does not draw.
  `delivered/components/music/tempo-panel.card.html` draws the panel on the song page while a recording plays, as the Claude Design page's TempoPanel card does: with the click stopped it sits whole under the Listen strip; while the click plays it folds to a strip under the Listen strip; a tap on the strip opens the full panel upward over the chart, with the Listen strip out of sight until the panel folds, 3 seconds after the count-in or the last touch.
  The click-through's song screen (`ui_kits/ios/SongScreen.jsx`) still keeps the full panel while the click plays and has no Listen strip.
- A word a chord splits differs from `delivered/ChordChart.jsx` until the Claude Design page is updated (issue #1124, built in the app first and recorded here): where a chord is wider than its syllable and the next syllable of the same word follows it, a hyphen in `text-secondary`, in the lyrics' font and on their baseline, stands centred in the gap, so "Je - sus" reads as one word.
  It stands only between letters or numbers on both sides and only in a chord line, never in lyrics only, between words or after a chord before punctuation.
  It needs a gap of at least 0.3 of a hyphen's width; a gap under 1.5 hyphens widens to that, so the hyphen never touches the letters, and a smaller gap stays bare.
  Where two chords stand side by side between two syllables of one word (spir[C][G]it, issue #1143), the first stands over nothing, and one hyphen spans the room of both.
  `delivered/components/music/split-word.card.html` draws the rule at three text sizes in light and dark, with two chords inside a word and the places where no hyphen stands.
- Share a chord page panel (PLS-689): the share sheet panel PraiseLineup shows over a chord page is built from the app's existing parts (sheet header, list rows with the group mark, badges, the chart's first section, the banner) and has no screen in `ui_kits/ios` yet, so it is ahead of the Claude Design page and still has to be drawn there.
  It is `ios/PraiseLineupShare/SharePanelView.swift`.

- My part (PLS-583, direction B): Settings shows seven icon tiles (Guitar, Piano or keys, Ukulele, Bass, Drums, Vocals, Song leader) in `ui_kits/ios/SettingsScreen.jsx`; Song leader, shown only in church groups, also asks what the leader holds (Guitar, Keys, Drums or Voice) and takes that instrument's screen.
  New icons `ukulele` and `bass` are in `assets/icons` and `components/core/iconData.js` (and `_ds_bundle.js`).
  The Claude Design page could not be reached from this session (it needs `/design-login` in an interactive session), so these files are ahead of the page and must be pushed there.
  The app builds the tiles (PLS-600) in `Screens/MyPartTiles.swift`, with `ukulele` and `bass` as image sets in the asset catalog (`Icon-ukulele`, `Icon-bass`; SF Symbols has neither).
- Chart columns differ from `delivered/` until the Claude Design page is updated (PLS-585, the captain's choice to build in the app first): with Columns on Auto and Fit to screen on, the app takes two columns on every screen, stage mode included, where `ui_kits/ios/SongScreen.jsx` takes two only on a wide screen and `StageScreen.jsx` ignores the song's own choice.
  Auto takes one column where a word would break at the smallest text size, a column would be narrower than seven text sizes, one column needs fewer pages, or the second column would stay empty; a song set to 1 or 2 keeps it in stage mode too; with Fit to screen off Auto stays one scrolling column.
- No keys, tokens, passwords or email addresses are in any text file of the zip.
- Songbook (PLS-699, the captain's choice to build in the app first): the starter songs are named Songbook, with a sheet music icon (`file-music`, new in `assets/icons` and `components/core/iconData.js`) on the Library tab and the row badge.
  `components/lists/SongRow.jsx`, `components/groups/GroupChips.jsx` (an option may carry an `icon`), `ui_kits/ios/LibraryScreen.jsx` and `data.js` carry it.
  The app maps `file-music` to the SF Symbol `music.pages`.
  These files are ahead of the Claude Design page, which still has to be brought in line.

- Library, libraries first (PLS-764, built in PLS-765): `ui_kits/ios/LibraryScreen.jsx`, `IPadApp.jsx`, `App.jsx`, `data.js`, the two `index` pages and the two READMEs were copied from the Claude Design page after it gained the Library home, one library (A to Z, Recently added, letter index), search across libraries and the iPad sidebar's libraries, with the component namespace renamed as above.
  The app builds the captain's picks only: the shelf is Recently opened, search results sit under each library, and the iPad lists the libraries on Library's home as the phone does.
  Since PLS-1108 the iPad kit draws that by default, here and on the Claude Design page; its iPad libraries switch on Sidebar keeps the design's sidebar libraries, which are not built.
  Its light look is still linen, not the app's light themes.
  The Add song sheet is no longer behind: see Add song (PLS-1190) below.

- Listen strip (PLS-787): `delivered/components/music/listen-strip.card.html` draws the strip the app builds, with cover art, Stop beside Play or Pause, the Spotify icon beside Open in Spotify, the lost-link and resume notes, and the accessibility-size layout.
  It is on the Claude Design page as the Listen strip component (group Music, `components/ListenStrip`), and the captain looked at it there and approved it; the app already matches it, so nothing more is built from it.
  The moved-on and ended states, Open in Apple Music in Listen's saved view and Connect Spotify in Listen (PLS-786 piece 1) are on the card here and still have to be copied onto the Claude Design page: ahead of the page until then.
  The strip's room on a short page (PLS-827) is on the page: with the dock it takes at most two thirds of the page and scrolls past that, in the Listen strip component's preview note, a small page figure and its README.
- Spotify on stage and in Listen (PLS-1065, Spotify's design guidelines; Claude Design's standalone product is closing, so it is recorded here): `delivered/components/music/spotify-attribution.card.html` draws the row stage mode shows under its top bar while a Spotify recording plays (the cover with 4-point corners, track, artist, the Spotify icon leading Open in Spotify; no cover at accessibility text sizes; no row for Apple Music), the icon as an Open in Spotify link beside each Spotify result and the saved pick in Listen, and the terms-of-use line under Connect Spotify.
  `listen-strip.card.html` now shows no part buttons on a Spotify recording.
  Both are ahead of the Claude Design page, which still has to be brought in line.
  The app builds them in `Screens/Stage/StageNowPlaying.swift` and `Listen/ListenSheet.swift`.

- Tuner, a finished string: `delivered/components/music/tuner-finish.card.html` draws the tuner card and plays it: the ring that closes over the half-second hold, the large tick, the call to the next string, every string done, the sound button, the mode button with a picked string, the cents beside the note and the last reading.
  It shows light and dark, iPhone and iPad, the largest text, Reduce Motion, and guitar, bass, ukulele and Chromatic; its rules are in `TunerFinish.prompt.md` beside it.
  It is on the Claude Design page as the TunerFinish component (group Music, `components/TunerFinish`), with the same drawing and the same rules.
  The app builds it in `Screens/Tools/TunerTool.swift` and `TunerHeadstock.swift`; the sound is `FinishChime.swift` in the `PracticeAudio` package.
- Tuner, instrument picker and strum check (PLS-844 piece 3): `delivered/components/music/tuner.card.html` draws the instrument and tuning sheet (acoustic 3+3, electric 6-in-line, bass 4 and 5, ukulele 2+2 headstocks, Chromatic), the fixed tunings, the reference pitch stepper (430 to 450 Hz), hear the note, and strum check.
  Ahead of the Claude Design page (its standalone product is closing), which still has to be brought in line.
  The app builds all of it.
  Differences in the app: the Hear the note speakers sit under the tunings of the instrument being tuned, and acoustic and electric guitar are both rows with the two headstock tiles above them.

- Metronome, past lineups (PLS-888 piece 2, the captain's choice to build in the app first; Claude Design's standalone product is closing, so it is recorded here): `ui_kits/ios/ToolsScreen.jsx` draws the switch as Lineup | Free, and under it a date row (an overline Next date, or Earlier date in the warning text colour, the day as a headline, "Sunday service · N songs" as a subhead, and a secondary small Change button).
  Change opens a large sheet, Choose a lineup, made of Home's own date rows: each group's next date under Next date, then every earlier date under month headings, newest first; a date with no songs is at 40 percent opacity and does not respond, except the open group's next date, which stays pickable as the way back from an earlier date.
  The sheet, its rows and the date row's Earlier look are ahead of the Claude Design page, which still has to be brought in line.

- Metronome for Just me (issue #948, built in the app first and recorded here, as the past lineups were): a Just me player has no dates, so `ui_kits/ios/ToolsScreen.jsx` draws their Lineup side with their setlist's songs, as Start stage mode plays them, under a setlist row in the date row's place: an overline Setlist, the setlist's name as a headline, "N songs · about M minutes" as a subhead, and no Change, since Just me keeps one setlist.
  With no songs in the setlist the app shows no row and the tempo card reads "No songs in your setlist yet.
  Free plays any tempo."
  Ahead of the Claude Design page, which still has to be brought in line.

- First songs (PLS-923): `delivered/components/lists/first-songs.card.html` draws a new player's first songs: Practice on a new start with Choose your first songs (Pick from the Songbook, Add your own), Practice after picking two, the Songbook picker (search by title, writer or key, a tick per row, Add N songs, Save when only unticks changed), the No songs yet card, the Add song sheet's Pick from the Songbook row, the setlist sheet with no songs, Add to my songs and In my songs on a Songbook song's page, and a leader's picker for a group (In the library, Add N songs to the group).
  It is on the Claude Design page as the First songs component (group Lists, `components/FirstSongs`).
  The app builds it, with no feature switch since PLS-1074, in `Screens/Practice/SongbookPicker.swift`, `GettingStartedCard.swift`, `PracticeScreen.swift`, `LibraryScreen.swift`, `SongChartPane.swift` and `GroupGettingStartedCard.swift`; there the two buttons are small (`.sm`) and stack at the accessibility text sizes.
  Step one's two buttons carry no icons, in the app and in `delivered/`: with the file-music and plus icons, the pair no longer fits side by side on an iPhone at the default text size.
  A leader's picker for a group reads "Songs you add go into the library of <group>, for everyone in it.", as the app does, so the line also works for a church and for a name ending in s.
  The Claude Design page's First songs component matches: no icons on step one's buttons, and the same group line.

- Who serves, a former member (issue #1590): `delivered/components/groups/who-serves.card.html` draws the row of somebody who served on a date that has started and has left the group since: Former member in the name's place and a plain person icon in the avatar's, in light and dark, in Edit, when they had said they could not come and at a large text size, beside a coming date where their part is open.
  Its rules are in `WhoServes.prompt.md` beside it.
  It is on the Claude Design page as the WhoServes component (group Groups, `components/WhoServes`), with the same drawing and the same rules.
  The app builds it in `Screens/Lineup/ScheduleScreen.swift` (`RoleRow`).

- Song order (PLS-750): `delivered/components/music/song-order.card.html` draws the order a song is played in as a strip of soft section tags joined by arrows under the song's title (the written order, or the team's), the Song order sheet (headed "As the recording sings it" in the same footnote line while a recording times the song) for someone who may change the team's chart (drag to move, Add a section, remove a section played more than once, Back to written order, Save) and read only for everyone else, the Display sheet's Song order switch (On every song) and the strip in stage mode.
  It is on the Claude Design page as the Song order component (group Music, `components/SongOrder`); the sheet opened on a recording's order is its own state there and on the card since PLS-1108.
  The app builds it, with no feature switch since 0.6.0, in `Domain/SongOrder.swift`, `Screens/Song/SongOrderStrip.swift`, `Screens/Song/SongOrderSheet.swift`, `SongChartPane.swift`, `SongSheets.swift` and `Screens/Stage/StageView.swift`.
- Song progress (PLS-975): `delivered/components/music/song-progress.card.html` draws a person's own mark on a song (Learning, Can play, By heart) as a small label on Library and This Sunday rows, the Your progress row at the end of the song page's chart with the practice tempo against the song's (64 of 76 BPM), its one-menu form in a narrow column, and the one-tap Mark Can play offer that takes the marks' place after Mark ready.
  It is on the Claude Design page as the Song progress component (group Music, `components/SongProgress`).
  The app builds it, with no feature switch since 0.6.0, in `Domain/SongProgress.swift`, `Screens/Song/SongProgressRow.swift`, `SongChartPane.swift` and `DesignSystem/Components/Lists.swift` (`PLProgressBadge`).
- Practice loop (PLS-751): `delivered/components/music/practice-loop.card.html` draws the Loop <section> offer over the dock, the loop's panel (the section's soft tag, Looping or Pass N, a close button), the tempo ladder (the tempo large with its target, a progress track, a full-width Again, Ladder settings), Again held, the target reached, the Ladder settings sheet (Start and Each pass steppers) and the panel at the largest text size.
  It is on the Claude Design page as the Practice loop component (group Music, `components/PracticeLoop`).
  The app builds it, with no feature switch since 0.6.0, in `Screens/Song/PracticeLoop.swift`, `Screens/Song/LoopPanel.swift` and `Screens/Song/SongClick.swift` and `Screens/Song/SongLoopControls.swift`.
- Tab names (issue #1268): the tabs read Home, Library, Tools and Groups for everyone, and Home's icon is Lucide's `house`, new in `assets/icons`, `components/core/iconData.js` and `_ds_bundle.js`.
  `ui_kits/ios/data.js`, `HomeScreens.jsx`, `IPadApp.jsx` and `SundayScreen.jsx` carry it; the page of two or more groups is titled Home, and This Sunday, Next gig and Practice keep their titles.
  The Claude Design page carries the same names and icon.
  The app maps `house` to the SF Symbol `house`.
- Start or join from the one group's page (issue #1458): `ui_kits/ios/HomeScreens.jsx` draws `StartOrJoin`, a tinted + in the title bar of `TeamScreen.jsx` and `BandScreen` (`GroupsScreen.jsx`) for a person in only that group, with a menu of Start a group and Join with a code.
  The Claude Design page carries the same button.
  The app builds it in `Screens/Groups/PlayWithOthersCard.swift` (`StartOrJoinMenu`).
- Today's practice: `delivered/components/lists/todays-practice.card.html` draws the first tab's card with one or two songs to practise today before the next date (a Played mark on a song played today), this week's practice days as seven circles against the person's goal with the Goal menu (1 to 7 days a week), the card with no date (Songs you're learning for songs marked Learning, else From your setlist) and the Daily practice reminder in Settings > Notifications.
  It is on the Claude Design page as the Today's practice component (group Lists, `components/TodaysPractice`).
  The app builds it, with no feature switch since 0.6.0, in `Screens/Practice/TodaysPracticeCard.swift`, `Screens/NotificationsScreen.swift` and `Notifications/PracticeReminder.swift`.

- Add song (PLS-1190, drafted here and approved by the captain before the app is built; Claude Design's standalone product is closing and its page needs a sign-in, so it is recorded here): `delivered/components/lists/add-song.card.html` draws the new Add song flow.
  Add to, Pick from the Songbook and the free-songs line keep their place, words and the cases where they show, so the later pieces do not move them; Pick from the Songbook stays first, with its sky tile and chevron.
  The sheet then shows two rows with one pattern: Import a chord sheet (One you already have; a volt tile with Lucide's download icon, a tray with a downward arrow) opens Files, Photos, Scan with the camera and Paste, each with a one-line subtitle; Create a song (Write one, or combine two) opens Write it and Combine songs.
  Paste is drawn as a panel row with a Paste button, because iOS's system Paste button is a view and a menu holds only actions; whether it can sit inside a menu is unverified on a device.
  One editor, titled New song, reads chords above the words and ChordPro in one chart box, with section chips, a status line with the number of chords read, the live preview and Beats per chord only when the text holds only bracket chords; a lone web address shows Read this page and a connection note and keeps Save off.
  The chart box is the Chart field of the Claude Design page (group Forms, PLS-1183): 300 points tall, taller with the text size up to 420, scrolling inside itself, however long the chart.
  The typed line and the next one stay in the box and above the keyboard, and after the caret moves, typed or by an arrow, the page moves so that the box's whole border shows, its bottom edge 8 points above the keyboard or its top edge 8 points below the top bar (2 points at each end on an iPad Pro 11 on its side, where the room is 4 points taller than the box), or as much of the box as fits; after + Verse, + Chorus, + Bridge or a second paste the end of the chart shows, with the caret on a new section's empty line.
  The import review names a file with no chords as "Not saved: no chords found in this file".
  Every way in follows bring or make, check, save.
  `ui_kits/ios/LibraryScreen.jsx` (`AddSheet`) draws the two rows and their menus, and `components/core/iconData.js` and `_ds_bundle.js` gain the Lucide icons `download`, `image`, `camera` and `file-text` (Lucide 0.460.0, as the rest of the set).
  Ahead of the Claude Design page and of the app, which are built from it in the later pieces of PLS-1190.
  In the click-through the Songbook row opens the Songbook library on an iPhone, where the app opens its Songbook picker, and the row always shows, where the app shows it only when Add to is a group or Songbook songs are hidden.

## Light themes

The app's light mode has three themes, as data in [`delivered/tokens/themes.css`](delivered/tokens/themes.css) and `tokens.json` (`lightThemes`): Volt by day (the default), Fresh evergreen and Sunrise.
A person picks one in Settings › Appearance, and the theme sets the app icon (`--theme-icon`; iOS shows its own alert when the icon changes).
`generate_tokens.py` turns each block into `DesignTokens.lightThemes`, the picker lists them from there, and `LightThemeReadabilityTests` holds every theme's text pairs at 4.5:1 and the ready mark at 3:1.
To add a theme, copy a block in `themes.css`, change its `data-light-theme`, `--theme-name`, `--theme-icon` and values, add the same entry (with its `icon`) to `tokens.json`, add the icon's `<icon>.appiconset` and a `<icon>Tile.imageset` picture to `ios/PraiseLineup/Assets.xcassets` and its name to `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES` in the Xcode project (unless it is `AppIcon`, the main icon), add the theme's name with its Dutch translation to `ios/PraiseLineup/Localizable.xcstrings` (the picker draws it through `plLocalized`), and run the generator; nothing else changes.
Dark mode never reads the themes.
Stage mode follows the app's light or dark and the chosen light theme by default (Settings › Appearance › Stage mode: Same as app, Dark or Light), and its page number, Next label and arrow use text-secondary, not text-tertiary, for 4.5:1 on the light page; the Claude Design page still shows a stage that is always dark.
These files are ahead of the Claude Design page, which still has to be brought in line.

- Today's practice card at the accessibility text sizes (built in the app first and recorded here, as Claude Design's standalone product is closing; the design draws the card only at the default text size):
  from the accessibility sizes the goal ("Goal: 3 days") stands under the title, which takes the whole row and breaks only between words, and each song's Played chip stands under the song's details instead of beside them, so the details keep the row's width.
  At the default sizes the title row and the song row are as drawn.
  Mark ready (`PLReadyCheck`) keeps its words on one line at the default text size, also in the song page's narrow chart column; from the accessibility sizes it may wrap between words.
- Source buttons (issue #1260): `components/lists/SourceFilter.prompt.md` and `source-filter.card.html` come from the Claude Design page, where they were designed first, with two pointers to them in `GroupChips.prompt.md` and `combine-song-sheet.card.html`.
  The app builds them in `Screens/Library/SongPickerList.swift`.
- Sign-in rows (issue #1269): the rule in `components/lists/ListRow.prompt.md` for Apple's and Google's own marks comes from the Claude Design page, which holds it in ListRow's guidelines and draws the rows in ListRow's preview; `sign-in-rows.card.html` is the same drawing for this export.
  The app draws the tile with `PLSignInTile` in `DesignSystem/Components/Lists.swift` and shows it in Settings, Sign-ins.
- Icons and colors for every library (issue #1270): `components/groups/LibraryLook.prompt.md`, `library-look.card.html` and the gray look tokens in `tokens/colors.css` and `tokens.json` come from the Claude Design page, where they were designed first.
  The app builds them in `Screens/Library/LookSheet.swift` and `Screens/Library/LibraryLooksScreen.swift`; a color of the person's own is worked out in `ios/Packages/Domain/Sources/Domain/LookColor.swift`, since no token can hold it.
- Combine songs' song pickers (the songs read model task): the app opens a large sheet with one search and every listed song as song rows, drawn lazily, instead of a dropdown with an entry for every song.
  `delivered/components/lists/combine-song-sheet.card.html` draws the sheet, and `ui_kits/ios/MergeScreen.jsx`'s `SongPick` opens it, built from the kit's own `Sheet` (large, grabber, X), `SearchField`, `ListGroup` and `SongRow`.
  A row reads title, then artist, time signature and tempo, with the key as a chip, and the list includes the song in the other slot, as in the app.
  The sheet lists only songs that may go where the new song goes, with a footer line for a song added to Mine; that was built in the app first and recorded in this export, and the Claude Design page does not have it yet.
  Both were sent to the Claude Design page through its Ask Claude, whose own report says it ran the kit (open, search, no match, pick, close) and viewed the card at 780 x 900.
  Unverified: nobody on the crew has looked at the page itself, so whether the page matches these files, including `MergeScreen.jsx`'s `key={n}` and no-`exclude` edits, is not checked; the repo files were rendered locally only.
  The page keeps the kit's namespace under its earlier name, as the rest of this export does (see the first paragraph).
- Dark mode's danger red (issue #1730): `--red-400` and the dark `--danger` in `tokens/colors.css` and `tokens.json`, and `--red-500` for the badges in `TabBar.jsx` and `ui_kits/ios/IPadApp.jsx`, are on the Claude Design page too, where they were set first.
  In dark mode red text reads at 4.5:1 or better on the page, on cards and on sheets, and `LightThemeReadabilityTests` measures it.
  A fill under white keeps red-500 in both modes, since white on red-400 reads at 3.0:1: the tab bar's badge and the row tile `PLRowTile.danger`.

## Updating

When the team sends a new version, replace `delivered/` with the new zip's contents as a whole, then re-apply the light themes: restore `tokens/themes.css`, the `accent-fill` lines in `tokens/colors.css`, the `themes.css` import in `styles.css`, `tokens.json`'s `lightThemes` and the README lines about them (they are in git history under feat(ios): three light mode themes), unless the team's export already carries them; then run `python3 ios/Tools/generate_tokens.py`.
Update the source lines above.
