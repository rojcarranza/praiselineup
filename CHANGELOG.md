# Change log

Every version of the PraiseLineup app, newest first. Each section is drafted by `ios/Tools/release.py changelog` from the commit subjects and then edited by hand. See `docs/RELEASING.md`.

## [Unreleased]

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
