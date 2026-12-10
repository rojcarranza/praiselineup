# Notes for Review

The text App Review reads, pasted into App Store Connect's **Notes for Review** on each submission. Apple's guideline 2.3.1 asks for new features to be "described with specificity", and generic descriptions are rejected. `release.py upload` and `release.py notes-check` refuse a build whose code holds a feature switch with no `## <switch>` section below, so a switch cannot ship undescribed. A section is named exactly as the check lists the switch: a remote switch by its key, a build-time switch as `Type.releaseEnabled`. Keep a section's words true for the build: say what App Review sees when the switch is on, and that it is off in this build when it is. Switches are explained in `docs/TECH-SPEC.md` section 13 and turned on by the routine in `docs/RELEASE.md`.

The paragraphs before the first `## ` heading are pasted into Notes for Review too, as the introduction.

PraiseLineup is free. Anyone can sign in with Apple, which creates a church on the live server, so no demo account is needed.

A song's Listen sheet plays its recording from Apple Music, or from Spotify for a person who connects a Spotify Premium account in Settings or in Listen.
The app is on Spotify's development tier, which lets only the accounts the owner adds connect, so a reviewer's own Spotify account will not connect; Apple Music and Open in Spotify work for anyone.
While a Spotify recording plays, the song page and stage mode show its cover, track, artist and Spotify's icon with Open in Spotify, and Listen marks each Spotify result with the icon as a link to the track.
Nothing the app gets from Spotify is sent to our server or to any other service.
Connecting Spotify means agreeing to the terms of use at praiselineup.com/terms, linked from Settings and from Connect Spotify.

## chord-timing

Off in this build for everyone until the app's owner turns it on, for the owner's own group first. When on, a song that has a recording (picked from Apple Music in Listen, linked on the lineup or found by a search; a Spotify pick is never used) is timed on the phone itself: the chords' beats are worked out from the recording's timed lyrics, with no button and nothing written into the team's chart. The chord light follows only the metronome click and never a recording, and the click pauses a recording that plays. In Edit chart, For everyone, a tempo note shows only on a chart whose tempo is far from the recording's. Nothing is saved by it.

## licensed-catalog

Off in this build while the app's owner has no licence deal, for the review account too. Once on, songs the owner licensed show in a church group's Library under Catalog, with who licensed them and until when under each chart. While no licence exists the catalog is empty.

## listen-parts

Off in this build until the owner turns it on, for the owner's own group first. When on, while a recording plays from Apple Music, the player bar shows a row of buttons named after the song's parts (Verse 1, Chorus, and so on) when LRCLIB has timed lyrics for the recording. A button moves the recording to that part. A recording playing from Spotify gets no part buttons.

## library-home

Off in this build until the owner turns it on, for the owner's own group first. When on, Library opens on a list of the person's libraries (each group, Mine, the licensed catalog for church groups while its switch is on, and the Songbook) with one search across them and a shelf of the charts opened last. A person in one group, or playing alone, opens straight on that group or on Mine. A library opens on its own A to Z or Recently added list with a letter index, and on iPad each library is a row under Library in the sidebar. The shelf, Recently opened, keeps up to ten chart ids on the device only and is never synced. With the switch off, today's Library is unchanged.

## LibraryHome.releaseEnabled

Off in this build. This is the setting that decides the libraries-first Library (see library-home) for signed-out people, who have no server switch to read. While off, signed-out people see today's Library.

## first-songs

Off in this build until the owner turns it on, for the owner's own group first.
When on, a new player starts with no songs instead of every Songbook song: Practice's Getting started card opens on Choose your first songs, with Pick from the Songbook and Add your own.
Pick from the Songbook opens a list of the 1182 songs that come with the app, with a search and a tick on each row; the ticked songs then show in Practice, the Library and the setlist picker.
The same list opens from the Add song sheet, the setlist sheet and the Library's Songbook tab, and a Songbook song's page has Add to my songs.
A band or church leader picks Songbook songs into the group's library from the group's Getting started card.
Picks are kept on the device only.
A player whose Songbook switch in Settings is already on keeps every song.
With the switch off, a new player starts with every Songbook song, as before.

## FirstSongs.releaseEnabled

Off in this build.
This is the setting that decides a new player's first songs (see first-songs) for signed-out people, who have no server switch to read.
While off, a new Just me player starts with every Songbook song, as before.

## song-order

Off in this build until the owner turns it on, for the owner's own group first.
When on, a song's page shows the order the song is played in under its title, as section names joined by arrows (for example Intro, Verse 1, Chorus, Verse 2, Chorus, Bridge), and stage mode shows the same line under the song's title.
The order is the one the chart is written in until the team sets its own.
A tap on the line opens Song order: someone who may change the song for the group (the person's own songs, or the group's songs for its leader) drags the sections into another order, adds a section again or takes out an extra time of one, and saves; the order is written into the song's chart, so everyone in the group sees it and the click and the chord light follow it.
Everyone else reads the order with a line saying why they cannot change it; the Songbook's songs keep their written order.
A Song order switch in a song's Display sheet hides the line on every song on that device.
With the switch off, the song page and stage mode are as before.

## SongOrder.releaseEnabled

Off in this build.
This is the setting that decides the song order (see song-order) for signed-out people, who have no server switch to read.
While off, signed-out people see no song order.

## song-progress

Off in this build until the owner turns it on, for the owner's own group first.
When on, each song carries the person's own progress mark: Learning, Can play or By heart.
It is private: no leader or teammate sees it.
The end of a song's chart shows Your progress with the three marks, and, while the person practises slower than the song, their practice tempo against the song's (for example 64 of 72 BPM).
Marking a song ready for a date offers Can play in one tap; the app never lowers a mark.
Library and This Sunday song rows show the mark as a small label.
There are no points, scores or streaks.
With the switch off, the song page and the song rows are as before.

## SongProgress.releaseEnabled

On in this build.
This is the setting that decides song progress marks (see song-progress) for signed-out people, who have no server switch to read.
While on, signed-out people see the same progress marks as signed-in people.

## practice-loop

Off in this build until the owner turns it on, for the owner's own group first.
When on, while a song's own click or backing band plays, a tap on a section's name on the chart offers Loop for it; Loop plays that section over and over until its close button, and the song then plays on.
A Tempo ladder switch on the loop's panel starts the click slower than the song's tempo (80% of it) and raises it a little after each time through, up to the song's tempo; an Again button, or a page-turner pedal, keeps the tempo for one more time through.
The tempo reached is kept as the person's own practice tempo for the song; the team's tempo does not change.
Stage mode is unchanged.
With the switch off, the song page is as before.

## PracticeLoop.releaseEnabled

On in this build.
This is the setting that decides the practice loop (see practice-loop) for signed-out people, who have no server switch to read.
While on, signed-out people see Loop and the tempo ladder.

## practice-today

Off in this build until the owner turns it on, for the owner's own group first.
When on, the first tab (This Sunday, Next gig, Lineup or Practice) shows a Today's practice card under the next date with one or two songs to practise today, chosen from the date's songs the person has not marked Ready yet (with no date, from the songs they marked Learning, else their own setlist).
A tap opens the song's page.
The card also shows this week's practice days against a weekly goal the person picks (3 days a week until changed).
A day counts once the click, the band or a section loop plays on one song's page for 2 minutes.
This record stays on the device and is never sent anywhere.
Settings > Notifications gets a Daily practice reminder switch, off until the person turns it on, with a time: a notification made on the device that names today's songs.
It never comes while stage mode runs or in the 3 hours before a date.
With the switch off, the first tab and Settings > Notifications are as before.

## TodaysPractice.releaseEnabled

On in this build.
This is the setting that decides Today's practice (see practice-today) for signed-out people, who have no server switch to read.
While on, signed-out people see the Today's practice card and can turn on the practice reminder.

## Payments.releaseEnabled

Off in this build. PraiseLineup is free for now: there is no purchase, no song limit, no Plus screen and no App Store check at launch, so there is nothing to buy in review.
