# Change log

Every version of the PraiseLineup app, newest first. Each section is drafted by `ios/Tools/release.py changelog` from the commit subjects and then edited by hand. See `docs/RELEASING.md`.

## [Unreleased]

## [0.7.0] - 2026-12-26

### Added

- Add song is one sheet: Import a chord sheet (now with Paste) or Create a song, with one song editor for both ways of writing chords.
- Paste a web address into the song editor and tap Read this page to fill in the song.
- When you pick a song from more than one library, a button for each library narrows the list.

### Fixed

- Following the leader: a late page turn or exit no longer takes the next leader's set.
- Saving a key or tempo for the team no longer removes a song another leader added to the setlist.
- A leader's change to a date reaches your phone even if you tap Ready while it is on its way.
- The song editor asks Keep theirs or Use mine when a teammate changed the song since you opened it.
- A song saved again while the last save is still being sent keeps your newer words.
- After signing out, the next person no longer sees your groups, songs or posts, and the phone stops getting your notifications.
- A photographed or scanned two-column chord sheet comes in in the right order, and a large letter in a corner is no longer read as a chord.
- Add song reads a file by what is in it, not by the end of its name, and names any file it could not save.
- The chart box in the song editor keeps its whole border in view while you type.
- The hints in the iPad's empty song panes are easier to read.
- A feature that needs a newer version of the app now stays off on older versions, starting with this one.

### Improved

- Typing in a long song is faster, and the chart now scrolls inside its own box.
- Library search is faster, from the first letter.
- Library, Add from library, Build a setlist, Combine songs and the editor's tags search and sort songs the same way.

## [0.3.1] - 2026-12-04

### Fixed

- read a typed chord sheet scanned on a Mac with every line whole
- file crash reports with deep call stacks without crashing again
- keep the metronome's picked side on an iPad after leaving Tools
- give every panel and stage mode the app's shared data
- leave none of the person's choices on the device after an erase
- scrolling a sheet's list no longer opens the row the finger started on
- keep a third of the page for the chart under a tall player bar
- line up the dock's labels at the accessibility text sizes
- play a date's licensed catalog song on a new phone after the switch goes off
- show a plain setlist's heading once on a date page
- erase Listen picks, recording answers and chord timings on Start over
- play a Just me player's own setlist on the metronome's Lineup side
- ask a day-old chord timing answer again with the app kept open
- keep the open group's next date pickable in the metronome's Choose a lineup

## [0.3.0] - 2026-12-04

### Added

- choose an earlier lineup in the metronome
- practise a passed date in stage mode
- the metronome opens on Free when the next date has no songs

### Fixed

- ask Live Activities at launch only after stage mode started one
- a hum under the lowest string no longer reads as a note, and a number clears after quiet

## [0.2.3] - 2026-11-29

### Added

- Listen: the Spotify and Apple Music player bar shows the cover art, a Stop button and a link that opens the recording in its own app.
- Listen: a song with no recording picked yet finds one from its lineup link or a search.
- Songbook: 283 free hymns and four openly licensed songs (CC BY 4.0), with their credits.
- Chord light: tap a section name while the click plays to move the light there.
- Timed songs light their chord light by default.

### Changed

- God is always written with a capital G in songs.
- Minor-key songs show their chords in their own key, and a minor key saved under a major name plays as the minor key.
- Guessed beats for a chart land on whole or half bars.
- Library opens and searches as fast with 5,000 songs as with 400, and a group's own songs come before the Songbook in the All list.
- The privacy policy's Timed lyrics section says "your device", not "your phone".
- Behind switches that stay off unless a group turns them on: chord timing from a recording's timed lyrics, the licensed song catalog, the libraries-first Library and the listen-parts jump row in the player bar.

### Fixed

- The count-in plays a full bar of clicks on every sound and never drops count 1.
- Edit chart's buttons and bottom row stay whole at the largest text sizes.
- On iPad, Settings comes back to its first page after another section was visited, and the sidebar keeps group names whole and scrolls.
- Date pages pass the accessibility contrast check.
- Songbook lyrics and credits are corrected against early printings.
- TestFlight builds carry the Google and Spotify settings and the TelemetryDeck id, so Sign in with Google is offered and usage counts are sent.
- The tuner names the right string, follows a note instead of judging each reading alone, and keeps its reading on screen until the next pluck.
- The Library returns to its top when a pull to refresh ends, however long the refresh took, on iPhone and iPad.

## [0.2.2] - 2026-11-24

### Added

- Share a chord page from Safari or Chrome straight to PraiseLineup; the song goes into the library you pick once you tap Save.
- Settings on the starter songs now reach your other devices.
- A leader can remove any date from its page, passed ones included.
- The starter songs are called Songbook, with a sheet music icon on the Library tab, the row badge and in Settings.

### Fixed

- In a church or band with more than one group, each Library row says whose song it is.
- Dutch sidebar names and the Stage mode title stay whole at the largest text sizes.
- The click lights a chord only while Auto-scroll is on.
- A chart section no longer splits into a column that is mostly empty.
- A starter song's settings still waiting in another group's queue stay there during a pull.

### In 0.2.1 but left out of its notes

- Two columns by default on every chart.
- Stage mode follows the app's light or dark look by default.
- A blocked group keeps its rows and unsent changes, shows a notice, and may be left.
- A date page opens its setlist songs.
- A date page opens each song in that date's own version.
- Members who share a display name are told apart.
- The song dock stays in reach above the drawing tools while Draw is on.
- On iPhone, the Sunday tab sits beside the drawing pen button.
- On iPad, Stage mode fills the screen after a keyboard has been up.
- Closing a first run opened from Settings returns you to Settings.
- Sign out, Delete my account and Start over sit beside the row that asks for them.
- Closed This Sunday announcements stay closed.
- Every notification kind has a mute and a tap destination.
- A sync round also sends other groups' waiting changes.

The commit subjects left out here are test, nightly and gate work, which the project does not list.

## [0.2.1] - 2026-11-21

### Added

- Practice: a backing band plays each song's chords with the click; songs with no beats get beats guessed from their words; a sing-along version from your own Apple Music or Spotify; a Sound button in the drummer's panel reaches the Band sound choice.
- Stage mode and drawing: one setting says who leads and who follows; a leader's page turns move every teammate's view; undo, redo and clear for a drawing on a chart; the drummer's page scrolls before it turns.
- Profile: choose a profile photo and see teammates' photos; a profile page to edit your name.
- Team and dates: Earlier lists past dates; an Edited badge while a published setlist's edit waits; a song's last-used date while planning; church events and a congregation calendar link; Request a song; a Getting started card for a new group.
- Songs and library: Mine for your own songs in a group; a Mine tab once you have a song of your own; Versions lists the server's saved versions; a group sees new releases from its artists; one recording picker for Spotify and Apple Music.
- Look: three light themes, Volt by day by default; the app icon follows the light theme.

### Changed

- Every chord name shows an accurate diagram, with the fret and fingers clear; chart section names are coloured tags; Save for team says where it writes.
- The eight old starter songs are retired, and new players start with the starter songs on.
- Who can make it counts only people with a part.

### Fixed

- A refused post or church event stays marked as not sent, with Try again and Delete.
- Use mine keeps the version shown, refused changes stay visible and are counted, and a team's tempo saves only the team tempo.
- A teammate's picture stays on screen while a newer one loads.
- A leader's own song goes into a group's setlist as the group's copy.
- Dutch says "deze iPhone" and "deze iPad"; Fit to screen stays under 18 pt on iPhone.

## [0.2.0] - 2026-11-15

### Changed

- Builds are now numbered upload.attempt: the first TestFlight build of this version reads 0.2.0 (1.1), the next 0.2.0 (2.1), and the count keeps rising across versions.
- Everything since the first test builds is in this version. The commit-by-commit list is in the project's history; builds 1 and 352 stay under 0.1.0.
