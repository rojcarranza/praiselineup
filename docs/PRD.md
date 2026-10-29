# Praise Everywhere: Product Requirements Document (v1)

| | |
|---|---|
| **Product** | Praise Everywhere (formerly "WT Lineup 2.0") |
| **Platforms** | iPhone and iPad, native. Android later. |
| **Owner** | Roj Carranza |
| **Status** | Draft, round 7. Free for now, with no limits, and a $0 monthly hosting bill while users are few. The backend is a Swift server (Q13). Round 5 spells out key change, capo, lyrics only, chord diagrams and adding songs (6.1 B and C, screens 10 and 11). Round 6 adds a metronome on every song screen, so a guitarist plays with the beat while reading the chords and lyrics. Round 7 fits the whole song on one screen in one or two columns, and adds text size, a light or dark choice and notes that can be hidden. Six open questions (Q11, Q12, Q14, Q15, Q16, Q17) use the recommended answer until the owner answers (section 14). |
| **Date** | 2026-10-27 |
| **Repositories** | `rojcarranza/Praise-Everywhere`: the iOS app (frontend) and this PRD. A new backend repository, proposed name `praise-everywhere-backend` (Q14), holding a Swift server. |
| **Companions** | [TECH-SPEC.md](TECH-SPEC.md) (iOS app); the backend tech plan, `docs/TECH-SPEC.md` in the backend repository |
| **Relation to Worship Lineup** | Built from scratch. The Worship Lineup web app and its database stay untouched and keep serving the owner's church until this app replaces them. |
| **Next use** | The owner will generate the app's design from this PRD in Claude Design. Section 7 is written for that. |

Labels used in this document:

- **Fact** statements come from a source listed in section 18.
- **Inference** marks a judgement, a proposed target or an estimate. It is not a sourced fact.

---

## 1. Summary

Praise Everywhere is the app where a church worship team **practices this Sunday's exact lineup, in its key and tempo**, plays it on Sunday from an offline stage view, and encourages each other in a team-only feed.

- Free for every church and every member for now, with no limits (owner's decision).
- A native iPhone and iPad app, with its own new backend in a separate repository, written in Swift like the app and hosted for free while users are few.
- Built later. The PRD is finalized first and used to generate the design.

Charts and setlists alone are free elsewhere, so they are the container, not the pitch (Inference).

---

## 2. Problem

**What hurts**

- Small worship teams prepare each Sunday from scattered charts, video links and group chats.
- Musicians practice alone, often in the wrong key or tempo, from different versions of a song.
- The leader cannot see who is ready until the Sunday run-through.
- Playing on Sunday from a phone means notifications, a screen that sleeps, and charts that fail to load on weak church Wi-Fi.

**Who feels it**

- Small churches. 69% of US congregations have 100 or fewer weekly attendees, and the median is 65 (Fact, source 1).
- Their worship teams are a handful of volunteers who rarely pay for Planning Center, MultiTracks and Moises together (Inference).

**Why now**

- The owner's team uses the Worship Lineup web app on iPads every Sunday. That proves the chart and lineup half.
- That web app serves one church, runs in a browser, and has no practice tools.
- The market has team planners and solo practice tools, but nothing joins "this Sunday's lineup" to "each musician's practice" for small churches (Inference from the competitor review, section 4).

---

## 3. Users

| Person | What they do in the app |
|---|---|
| **Worship leader** | Builds the lineup, sets keys, tempos and arrangement, writes script notes, invites the team, posts announcements |
| **Musician** (guitar, keys, bass) | Practices in the set key, reads chords, capo and diagrams, tunes, writes notes |
| **Drummer** | Practices to the click at the set tempo, adjusts and saves tempos, writes notes |
| **Vocalist** (lead and backup) | Reads lyrics only, practices the melody in key with their own audio |
| **Church admin** | Manages the serving rota, the church's licence details and teams |
| **App owner** (Roj) | Announces updates, blocks access, switches features on, reads anonymous usage counts, from admin screens inside the app |
| **Solo musician** without a team | Uses the starter library, tuner and metronome |

Everyone uses the app free in v1.

---

## 4. Positioning

**One promise:** practice this Sunday's lineup, together.

What the competition does (Fact unless marked, sources 2 to 9):

| Product | What it covers | Price |
|---|---|---|
| Planning Center Services + Music Stand | Planning, Sunday charts | Services free to 5 members; Music Stand $5 a month add-on |
| Charts by WorshipTools | Sunday charts | Free, unlimited musicians |
| OnSong | Charts for one musician | $29.99 or $59.99 a year |
| Worship Online, MultiTracks RehearsalMix | Team practice on their own catalog | Up to $150 a month; per seat |
| Moises, Ultimate Guitar Pro, iReal Pro | Solo practice | About $20 to $60 a year |
| Worship Drummer | Drummer click and practice | Not yet released |

The gap (Inference): team practice on the church's own songs, in any key, free for small churches.

What Praise Everywhere is **not**:

- Not a public chord library of current worship songs (licensing, section 8).
- Not a Spotify or YouTube play-along app (blocked, section 6.4).
- Not a public social network (the owner chose a team-only feed).
- Not a projection system for the congregation.
- Not a change to the Worship Lineup web app (the owner's decision).

---

## 5. Goals and success criteria

All targets below are proposed (Inference). The benchmarks behind them are Facts.

**Pilot: the owner's church, 8 Sundays after its TestFlight release (R1)**

- [ ] Every active team member with an iPhone or iPad joins within 30 days.
- [ ] 8 of 8 Sundays run from the app with zero chart load failures, including with Wi-Fi off.
- [ ] The leader publishes a lineup from library songs in under 5 minutes.

**Public: first 6 months after the App Store release (R2)**

- [ ] 50 churches use the app in a typical week.
- [ ] Crash-free sessions at 99.5% or better, App Store rating 4.5 or better. Contrast: Planning Center Music Stand reviews report crashes (source 11).
- [ ] No personal data in analytics. The usage dashboard shows counts only.

**Practice: 8 weeks after practice tools ship (R3)**

- [ ] At least 70% of scheduled members at the owner's church mark every song in the lineup "ready" before Sunday.
- [ ] At least 30% of active members in all churches open a practice tool in a typical week.

**Business:** set when a paid plan is decided (section 9). Benchmark for that day: only 17.3% of new apps reach $1,000 a month within two years (Fact, source 10).

---

## 6. Scope

Scope A (practice core) is the v1 goal (owner's answer, Q1). Section 12 ships it in three releases because of the 5-hour week (decision Q11). Requirements are P0 unless marked. Everything is free (owner's decision).

### 6.1 Version 1

**A. Accounts, church and teams**

- Sign in with Apple. Email one-time codes come with Android, because they need an email-sending service (assumption 11).
- A leader creates a church, enters its CCLI licence number (optional), and creates one or more teams, for example "Sunday band" and "Youth band" (owner's answer, Q2).
- Invite by link or code, sent through Messages, email or any app. Roles inside the church: church admin, leader, member.
- Minimum age 16; the person confirms their age at sign-up (owner's answer, Q6).
- A church admin can hand the church to another member.
- Delete my account, inside the app (App Store rule 5.1.1(v), source 13).
- Acceptance:
  - [ ] A new leader goes from download to a church with an invite link in under 3 minutes.
  - [ ] A member of church A can never read any data of church B (checked by backend tests, not only the app).
  - [ ] Account deletion removes personal data and keeps the church's songs and lineups.

**B. Song library**

- Each church has a **private library**. Copyrighted songs never leave it.
- A **starter library** of 30 public-domain hymns, charted by the owner, is visible to every user (owner's answer, Q4; section 8).
- **Add song**, one button in the Library tab, offers three ways:
  1. Type or paste the song in the chord editor, with a live preview of the chart.
  2. Import song files from the Files app: SongSelect chord-sheet PDFs and ChordPro files (SongSelect Premium exports ChordPro, source 14), one file, several or a whole folder. A review lists the songs before anything is saved, one song per CCLI number (several keys of one song become one song), marks songs already in the library, and names any file the app could not read fully, which is never saved with chords missing.
  3. The owner's church songs come from the church's own SongSelect chord sheets (its Worship Chords folder: 193 files, 140 songs), imported with item 2. Nothing in Worship Lineup changes and nothing is read from it (decision Q12).
- Starter hymns need no adding: they appear in every church's library with a "Starter" badge.
- Leaders and church admins add and edit songs; members read them (recommended answer, Q15).
- Every song keeps its credits: title, writers, copyright line, CCLI song number. Charts show the church's CCLI licence number.
- Search by title, artist and key. Archive instead of delete when a lineup uses the song. Revision history with restore.
- Acceptance:
  - [ ] A leader adds a song by pasting ChordPro text and filling the credits in under 2 minutes.
  - [ ] An imported ChordPro file keeps its title, writers, copyright and CCLI lines as song details.
  - [ ] No screen shows a church's songs to another church.

**C. Charts: key, capo, lyrics only and chord diagrams**

Song chart, practice song and stage mode share one toolbar.

- **Change key in two taps.** The Key button opens all 12 keys, with the original key marked and an "Original" button to go back. Up and down buttons move one semitone. Chords respell at once, with sharps or flats that suit the new key.
- **Capo.** Capo 0 to 11. The chart shows the shapes to play while the band's key stays the same, with a note such as "Capo 2: play G shapes, sounds in A".
- **Lyrics only.** One switch hides every chord, for singers. Section labels stay.
- **Tap a chord to see how to play it.** A sheet shows the guitar diagram: frets, finger numbers, open and muted strings, and barres. Swipe for other fingerings. With a capo, the diagram shows the shape played.
  - In stage mode a tap turns the page, so a long press opens the diagram.
- **Metronome on the chart** (owner's request, round 6). A Metronome button plays the click while the chords and lyrics stay on screen, so a guitarist practices with the beat while following the song.
  - Tempo and time signature come from the song, or from the lineup for a lineup song. Up and down buttons and tap tempo change it.
  - A slower tempo for learning is personal and remembered per song; it never changes the team's tempo.
  - Beat lights flash with each click, with beat 1 accented, so the beat is visible as well as audible.
  - A one-bar count-in before the first beat.
  - Auto-scroll: while the click plays, the chart scrolls by itself at a speed the person sets per song, so their hands stay on the guitar. A tap pauses it.
  - The click keeps playing with the screen locked (area F).
  - Lighting up each chord on the beat it is played needs the beats of each chord entered in the song. That is open question Q16.
- **The whole song on one screen** (owner's request, round 7). Scrolling or turning pages is hard while playing, so every song screen tries to show the whole song at once.
  - **Fit to screen** is on by default. The app picks one or two columns and the largest text that shows the whole song.
  - **Columns:** Auto, 1 or 2. Auto usually picks two columns on an iPad or a phone held sideways.
  - A section is never split across two columns unless it is longer than a column.
  - Repeated sections print once, then show as one line such as "Chorus again", so more fits. The person can print repeats in full instead.
  - Lyrics only and hidden notes free space, and the fit recalculates.
  - Text never goes below the smallest size the person sets in Settings (assumption 15). A song that still does not fit uses pages turned by tap, pedal or auto-scroll.
- **Text size.** A− and A+ in the toolbar make the text smaller or bigger in one tap. The size is remembered for that song, and Fit turns off for that song until the person turns it back on.
- **Light or dark.** Settings offers Automatic (follows the iPhone or iPad), Light or Dark. Stage mode has its own choice, dark by default, so a bright room or an outdoor service can use light.
- **Notes in songs** (owner's request, round 7).
  - Tap a line or a section heading to add a note, such as "softly here" or "stop on beat 4". A note can also sit at the top of the song.
  - Notes show beside their line in a different colour from chords and lyrics.
  - A **Notes** switch in the toolbar hides every note in one tap, and shows them again.
  - Who sees a note is open question Q17. The draft uses the recommended answer: notes are private, and a leader can share a note with the team on a lineup song.
- **Diagram strip.** An optional strip above the chart shows every chord in the song.
- **Nashville numbers and text size** stay in the toolbar.
- **Who sees a change** (assumption 13):
  - In the library, a key change is for that person's view only.
  - In a lineup, the leader's key is the team's key. A leader changing it from the chart picks "For the team", which updates the lineup like the lineup editor does, or "Just for me".
  - A member's own key on a lineup song shows a "Not the team key" badge with one tap back.
  - Capo, lyrics only, diagrams and text size are always personal and remembered per song.
- Acceptance:
  - [ ] Changing the key takes two taps: Key, then the new key.
  - [ ] Transposing a test set of songs through all 12 keys spells every chord correctly (sharps or flats follow the key).
  - [ ] Capo 2 on a song in A shows G shapes and G-shape diagrams.
  - [ ] Tapping any chord in the 30 starter hymns shows its guitar diagram, offline.
  - [ ] From any song screen, the click starts in one tap at the song's tempo and time signature, with the chart still readable.
  - [ ] A personal practice tempo for a lineup song does not change what the drummer or the rest of the team hears.
  - [ ] Every starter hymn of up to five verses fits on one iPad screen held sideways, without scrolling, at the default smallest text size.
  - [ ] Text size changes in one tap and is remembered for that song.
  - [ ] One tap hides every note on a song, and the fit recalculates.
  - [ ] A private note is never shown to anyone else.
  - [ ] A guitarist's personal capo does not change what the drummer or vocalist sees.

**D. Lineups and schedule**

- Build a lineup from the library: order, per-song key, tempo and time signature, arrangement (sections with repeats), notes, and the leader's script note.
- Reference links that open in Spotify, Apple Music or YouTube.
- Publishing sends a push notification to the scheduled members.
- Serving rota: who plays which role on which date.
- Services appear in the member's own calendar app, with their role, once they allow calendar access.
- Acceptance:
  - [ ] A drummer's saved tempo change for one lineup does not change the song's master tempo.
  - [ ] A rota change shows in the member's calendar the next time their app syncs.

**E. Practice**

- Practice view for each lineup song: chart in the set key, click at the set tempo with a count-in, and the arrangement in order.
- Guitar tuner.
- Own-audio practice player: import an audio file the member owns, change key (up to 12 semitones either way) and tempo (50% to 150%), loop a section. Apple's time-pitch unit supports both on audio files the app holds (source 16). The file stays on that device and is never uploaded.
- "Ready" marks: a member marks each song ready; the leader and the whole team see them (owner's answer, Q3).
- Acceptance:
  - [ ] The player changes key and tempo independently without stopping playback.
  - [ ] A ready mark reaches the leader's app within a minute when both are online, and syncs later when offline.

**F. Sunday stage mode and metronome**

- Opens the lineup full screen, keeps the screen awake, large type, now and next song.
- Works with no connection for any lineup published in the last 14 days.
- Page turns by swipe or Bluetooth page-turner pedal.
- Metronome that keeps running with the screen locked, preloaded with the lineup's tempos, with saved per-lineup tempos.
- Do Not Disturb: iOS does not let an app switch on a Focus. The app offers a "Worship" Focus filter and a one-time guided Shortcuts setup that turns the Focus on when the app opens (source 15).
- Acceptance:
  - [ ] With airplane mode on, every song of last Sunday's lineup opens in under 1 second.
  - [ ] The click stays in time for 10 minutes with the screen locked.
  - [ ] A Bluetooth pedal that sends arrow or page keys turns pages.

**G. Team feed**

- Posts inside a team only: announcements (leader), devotions and prayer requests (any member).
- A "praying" reaction. No public profiles, no posting outside the team.
- Safety (App Store rule 1.2, source 13): report a post, block a member, the leader removes posts, a published contact address, a word filter.
- Prayer requests expire after 30 days unless the author keeps them (Inference: limits stored sensitive data).
- Acceptance:
  - [ ] A reported post is hidden from the reporter at once and appears in the leader's review list.

**H. Owner admin (inside the app)**

- Admin screens visible only to the owner's account.
- App-wide announcements shown as an in-app banner.
- Maintenance message and a minimum supported app version.
- Block a church.
- Feature switches, global and per church, so a feature can go to one church first.
- Usage counts only: churches, active churches per week, lineups published, practice sessions.

### 6.2 Version 1.1 (next)

- **Backing band from the chart:** bass, drums and pad follow the chart's chords in the set key and tempo, the iReal Pro model (source 9). No recording is played, so no audio licence is needed (Inference).
- **Chord lights on the beat** (recommended answer, Q16): while the metronome plays, the chord being played lights up and the chart follows it. It uses the beats per chord that the backing band also needs, entered once in the song editor.
- Follow-the-leader page turns during the service.
- New releases from artists in the church's library (Apple Music API).
- "Request a song" button, to learn which songs to license first.
- Now and next on the Lock Screen (Live Activity).

### 6.3 Later

- A paid plan, decided after real use (section 9).
- Android, on the same backend. Skip can reuse the Swift app code; it is free and open source since January 2026 (source 21). 68% of Dutch mobile web traffic is Android (source 12).
- Sing-along with the vocals removed, on audio the member owns, using on-device song splitting (source 20).
- Church-wide space (events, the wider congregation).
- Licensed popular songs for every church (library layer 3, section 8).

### 6.4 Not building, and why

| Idea.md wish | Why not | Built instead |
|---|---|---|
| Play along with Spotify in the app | Development mode allows 5 users; wider access needs an organisation with 250,000 monthly users (source 19) | Open-in links, own-audio player, backing band (v1.1) |
| Change key of streamed songs | No audio access to Spotify or Apple Music tracks (sources 22, 23) | Own-audio player |
| YouTube audio without the video | YouTube API policies III.I.8 and III.I.9 (source 24) | YouTube opens with its video |
| Shared library of current worship songs | Subscriptions cover one church; PraiseCharts terms say music "cannot be shared with other churches" (source 25) | Church-private libraries plus the starter library |
| Public community | Owner's decision: team only. Rule 1.2 adds moderation duties (source 13) | Team feed |
| App switches on Do Not Disturb by itself | No iOS API (source 15) | Focus filter plus guided Shortcuts setup |
| Android members at launch | The owner ruled out changing the Worship Lineup web app, which was the stopgap | Android later (6.3) |

---

## 7. Screens and flows (for design)

This section lists every v1 screen so a design tool such as Claude Design can draw the app. The rest of the PRD gives the reasons.

### 7.1 Design principles

- **The design team's look** (delivered 28 October 2026, `design-system/`): Figtree for text and Newsreader for large titles, both bundled under the SIL Open Font License; SF Symbols; standard iOS controls tinted from the design tokens; light and dark mode, with a choice in Settings (assumption 10).
- **Where the design differs from this PRD, the design wins** (owner's decision, PRE-9): four tabs (Sunday, Library, Tools, Team) with Settings behind the avatar; no Practice tab; This Sunday and the lineup on one screen; a five-button song dock (Key, Capo, Click, Lyrics, Display); stage mode exits by press-and-hold, with taps on the right 70% going forward and the left 30% back; no stage click except the drummer's locked tempo panel; My part (Chords, Drums, Vocals); Combine songs instead of Move from Worship Lineup.
- **The whole song at a glance.** Song screens fit the whole song on one screen where possible, in one or two columns, because hands are busy on instruments.
- **Sunday first.** Stage mode is dark by default, with large type readable on a music stand. Chords stand out from lyrics by colour and weight and sit above the syllable they belong to.
- **Same screens, two roles.** Leaders see edit controls; members see the same screen read-only. No separate leader app.
- **Offline is normal.** A small "offline" badge, never a blocking error, on every screen that works from the device.
- **Big, calm controls.** Apple's minimum control size on iPhone and iPad is 28 by 28 points, with about 12 points of padding around bezelled controls; stage controls go well beyond that (source 33).
- **Text grows.** Support Dynamic Type; Apple suggests text that can enlarge to at least 200% (source 33). VoiceOver labels on every control.
- **Warm, plain words.** Ready marks are a check mark, not a score. No streaks or leaderboards.
- **iPhone and iPad.** iPhone uses a tab bar. iPad uses a sidebar and detail view and works in landscape on a music stand.

### 7.2 Navigation

| Tab (iPhone) | Holds |
|---|---|
| **Sunday** | This Sunday, lineup, lineup editor, stage mode |
| **Library** | Song list, song chart, song editor, import |
| **Practice** | Practice list, practice song, own-audio player, tuner, metronome |
| **Team** | Feed, new post, rota, members and teams, review queue |
| **Settings** | Account, notifications, calendar, Worship Focus setup, owner admin |

First run comes before the tabs: welcome, sign in, create or join a church, confirm age.

### 7.3 Screens

Each screen lists its purpose, what it shows, its actions, and the states to design.

**First run**

1. **Welcome.** The promise in one line and a picture of a lineup. Action: Sign in with Apple. State: no network.
2. **Create or join.** Two choices: Create a church; Join with an invite link or code.
3. **Create a church.** Church name, country, CCLI licence number (optional), first team name. Next: invite.
4. **Join a church.** Church and team name from the invite, display name, "I am 16 or older" confirmation. States: invite expired; already a member.
5. **Invite.** Share a link or a 6-character code; list of invited and joined people with roles.

**Sunday tab**

6. **This Sunday (home).** Next service date and time, team, my role; the lineup's songs with key and tempo; ready progress (mine, and the team's for leaders); an announcement banner; a large "Start stage mode" button. States: no church yet; no lineup yet (leader sees "Build lineup"); offline.
7. **Lineup.** Songs in order, each with key, tempo, time signature, arrangement summary, notes and reference links; the leader's script note; who is serving. Member actions: open song, practice, mark ready. Leader actions: edit, publish.
8. **Lineup editor (leader).** Add songs from the library, reorder by dragging, set key, tempo, time signature and arrangement (sections with repeats), notes, script note and links. Publish notifies scheduled members. State: draft versus published.
9. **Stage mode.** Full screen, dark unless the person chose light. The chart in the set key with the member's own capo, fitted to one screen in one or two columns where possible; now and next song; page indicator; tap zones and pedal page turns; a one-tap metronome with the song's tempo and small beat lights. Key, capo and lyrics only sit in a small menu. A long press on a chord shows its diagram. Exiting takes a deliberate gesture so a bumped screen never leaves. States: offline (normal); last page of the last song.

**Library tab**

10. **Song list.** Search; filters for key, starter or church songs, archived; each row shows title, artist, key and tempo, and a "Starter" badge where it applies. An **Add song** button (leaders) opens three choices: Type or paste, Import song files (SongSelect PDFs and ChordPro files, reviewed before saving), Combine songs. State: empty library with a pointer to the starter hymns.
11. **Song chart.** Chords over lyrics, each chord in colour above its syllable. Toolbar: **Key** (12 keys, original marked, semitone up and down), **Capo** (0 to 11), **Lyrics only**, **Metronome**, Nashville numbers, diagram strip, text size. **Metronome bar** at the bottom while the click plays: start and stop, tempo with up, down and Tap, time signature, beat lights with beat 1 accented, count-in, auto-scroll and its speed. **Tap a chord:** a sheet with its guitar diagram, finger numbers, open and muted strings, and other fingerings by swipe. **Fit** (on by default), **Columns** (Auto, 1, 2), **A− and A+**, and a **Notes** switch. Tap a line to add a note. Credits at the bottom: writers, copyright, CCLI song number, the church's CCLI licence number. Leader actions: edit, history. States: capo on ("Capo 2: play G shapes, sounds in A"); "Not the team key" badge; lyrics only; chord sheet open; metronome playing with auto-scroll; personal practice tempo ("Practising at 60, team tempo 72"); two columns fitted on iPad; one column on iPhone; too long to fit (pages); notes shown and hidden; light and dark.
12. **Song editor (leader).** ChordPro text with a live preview; required credit fields; section markers; revision history with restore. State: conflict ("your version or theirs").

**Practice tab**

13. **Practice list.** This Sunday's songs with my ready mark for each.
14. **Practice song.** The chart in the set key, with the song chart's toolbar and metronome bar; the click with count-in at the set tempo; the arrangement as section chips; "Mark ready"; a link to the own-audio player; my notes.
15. **Own-audio player.** Import a file; waveform with A and B loop handles; play and pause; key from -12 to +12 semitones; tempo from 50% to 150%; a note that the file stays on this device.
16. **Tuner.** Note name, a needle with cents sharp or flat, the guitar's six strings as a guide.
17. **Metronome.** Tempo with tap tempo, time signature, accent, count-in; this lineup's saved tempos.

**Team tab**

18. **Feed.** Posts from my team: announcements pinned on top, devotions, prayer requests with their expiry date; a "praying" reaction with a count; a menu to report or block. State: empty feed.
19. **New post.** Type (announcement for leaders, devotion, prayer request), text, and for prayer a "keep after 30 days" switch.
20. **Rota.** Service dates by month; roles and people for each date; my services highlighted. Leader action: assign people.
21. **Members and teams.** Members with roles and teams; invite; change a role (leader); the review queue of reported posts (leader).

**Settings tab**

22. **Settings.** Display name; notifications by kind; "Add my services to Calendar"; Worship Focus setup (a guided, step-by-step screen); Appearance (Automatic, Light, Dark) and stage mode appearance; default and smallest text size; hand the church to another member (church admin); delete my account; contact and privacy.
23. **Owner admin (owner only).** Announcements, maintenance message, minimum app version, feature switches, blocked churches, usage counts.

### 7.4 Key flows

1. **A leader's first Sunday:** Welcome, sign in, create a church, invite the team, add or import songs, build the lineup, publish.
2. **A member joins:** tap the invite link, sign in, confirm age, land on This Sunday.
3. **Practice:** a "lineup published" notification opens the practice list; the member practices a song with the click and their own audio, then marks it ready; the leader sees the progress on This Sunday.
4. **Sunday:** This Sunday, Start stage mode, the pedal turns pages, the next song follows, a deliberate exit.
5. **Prayer:** Team, New post, prayer request; teammates tap "praying"; the post expires after 30 days unless kept.
6. **Add a song:** Library, Add song, Type or paste, paste the ChordPro text, fill the credits, save; the song appears in search and can join a lineup.
7. **Play it your way:** open a song, Key, choose A; Capo 2 to play G shapes; tap C to see its fingering; the vocalist turns on Lyrics only.
8. **Practise with the beat:** a guitarist opens Amazing Grace, taps Metronome, slows it from 72 to 60 to learn the changes, hears one bar of count-in, and plays along while the beat lights flash and the chart scrolls by itself.
9. **The whole song on the music stand:** on an iPad held sideways, It Is Well with My Soul opens fitted in two columns; the player taps A+ once, adds the note "softly here" to verse 3, and hides notes before the service.

### 7.5 Sample content for mockups

Use public-domain hymns and invented people, never real copyrighted songs.

- Church: "Riverside Church"; team: "Sunday band".
- People: Anna (leader, acoustic guitar), Daniel (keys), Ruth (drums), Mark (bass), Esther (vocals).
- Lineup for Sunday: Holy, Holy, Holy (D, 4/4, 92 BPM); Come Thou Fount (D, 3/4, 90 BPM); Be Thou My Vision (D, 3/4, 84 BPM); It Is Well with My Soul (C, 4/4, 76 BPM); Amazing Grace (G, 3/4, 72 BPM). Keys and tempos are examples.
- Chart excerpt:

```
{title: Amazing Grace}
{lyricist: John Newton}
{key: G}
{tempo: 72}
{time: 3/4}
{start_of_verse}
A[G]mazing [G7]grace, how [C]sweet the [G]sound
That [G]saved a [Em]wretch like [D]me
{end_of_verse}
```

- Same line, key changed to A: A[A]mazing [A7]grace, how [D]sweet the [A]sound. With capo 2 it shows the G shapes again, with "Capo 2: play G shapes, sounds in A".
- Chord diagram for the sheet: C major, open position, strings low to high x 3 2 0 1 0 (low E muted; A string fret 3, finger 3; D string fret 2, finger 2; G open; B string fret 1, finger 1; high E open).

### 7.6 Wireframe prototype

A clickable wireframe prototype lets the owner and designers play these screens and flows in a browser before any iOS code or visual design exists. It covers all 23 screens, the 9 key flows and 8 concept pages, on iPhone, with the song chart and stage mode also on iPad held sideways. It uses grays only and fake data from section 7.5, and it saves nothing.

Open `prototype/index.html` in any browser or in Lavish Editor. [PROTOTYPE.md](PROTOTYPE.md) defines its scope: each screen, flow and concept, what is real and what is fake, and how to open it.

---

## 8. Song library and licensing rules

The library has three layers, so no member ever pays per song (Inference, built on sources 14 and 25 to 28).

| Layer | Holds | Who sees it | Who pays | When |
|---|---|---|---|---|
| 1. Starter library | Public-domain hymns with the owner's own chords; the owner's church's own songs; songs whose writers gave written permission | Every user | Nobody | v1 |
| 2. Church library | Songs the church imports from its own SongSelect or PraiseCharts, or enters under its own licence | That church only | The church, once, to its song provider | v1 |
| 3. Licensed catalog | Songs licensed from PraiseCharts or publishers | Every church | The owner | Later |

Rules the app enforces:

1. A song in a church library can never be copied to the starter library or another church.
2. Every song keeps its title, writers, copyright line and CCLI song number. US and EU law restrict knowingly removing copyright information (source 28).
3. No bulk or automated downloading from SongSelect or PraiseCharts, and no shared logins (source 25).
4. A hymn is public domain only when its words, tune and arrangement all are. In the US that means published 1930 or earlier (source 27).

---

## 9. Pricing: free for now

- **v1 is free** for every church and every person, with no member limit and no locked feature (owner's decision, round 3).
- **No purchase screens:** no paywall, no trial, no in-app purchase in v1.
- **Running costs while free:** Apple Developer Program ($99 a year). Hosting is $0 a month inside the free allowances of Google Cloud Run and Neon (owner's answer, Q13; sources 34 and 35).
  - Google asks for a billing card even for the free allowance (source 34).
  - Outbound data from the Netherlands is outside Google's free allowance; text-only charts should keep it to cents a month (Inference).
  - A budget alert at 1 euro warns before any real bill. Paid plans start only when use outgrows the free allowances.
- **Background for a later paid plan** (from the market research, not decided):
  - A per-church Team plan around $89.99 a year, bought by a leader in the app, members free (Inference).
  - Apple's Small Business Program takes 15% (source 18); offer codes can reward early churches (source 17).
  - Free-first apps convert 2.1% of downloads by day 35; pay-first apps 10.7% (source 10).
- **Wording:** the App Store page says "free" without promising "free forever", so a later plan breaks no promise (Inference).

---

## 10. Privacy, safety and App Store rules

- **Special-category data (Inference, needs a legal check):** membership of a church worship team and prayer requests reveal religious beliefs, a special category under GDPR Article 9.
  - Host the backend in the EU: the server in the Netherlands, the database in Frankfurt (sources 35 and 36).
  - The owner runs the server and can technically read church data, so access is limited to the owner, never browsed, and logged.
  - Keep feed content and song notes out of analytics and logs.
  - Let prayer requests expire.
  - A data processing agreement with the hosting provider.
- **Minimum age:** 16 in v1. The Dutch age of digital consent is 16. Younger members come after a legal check (owner's answer, Q6).
- **App Store rules that shape v1** (source 13):
  - 1.2: user posts need filtering, reporting, blocking and a contact.
  - 4.8: Sign in with Apple is offered.
  - 5.1.1(v): account deletion in the app.
  - 5.2.1: proof of rights for third-party content.
- **Analytics:** anonymous signals only (TelemetryDeck, which says it processes no personal data, source 29), plus counts from the backend.

---

## 11. Constraints

- One developer with AI help, about **5 hours a week** (owner's answer, Q8).
- Not built yet. The PRD is finalized and stored first, then used to design the app (owner's decision).
- Built from scratch: a native iOS app in `Praise-Everywhere` and a new backend in its own repository (owner's decision). **The Worship Lineup web app, its code and its database are not changed.**
- No GPL code in the app. Chord logic is written new in Swift (ChordSheetJS, used by the web app, is GPL-2.0-only, source 30).
- Budget: Apple Developer Program ($99 a year). Hosting stays at $0 a month until users outgrow the free allowances (owner's answer, Q13).
- The backend is written in Swift, the same language as the app (owner's answer, Q13).

---

## 12. Release plan

At 5 hours a week, scope A as one release would reach the App Store about 4.2 to 6.4 years after work starts (Inference). This plan ships it in three releases (decision Q11). No start date is set.

Effort is in focused weeks of about 40 hours, so one focused week is about 8 calendar weeks at 5 hours a week. Estimates include the Swift server (Q13), which adds about 2 focused weeks before R1 compared with a hosted backend such as Supabase (Inference).

| Release | Contents | Focused weeks | Hours | After work starts, at 5 h a week |
|---|---|---|---|---|
| R1 Your church on TestFlight | Swift server foundations (database, access checks, sign-in, sync, notifications), offline store, chord engine, library, editor, song file import (SongSelect PDF and ChordPro), charts, lineups, rota and calendar, stage mode, metronome on every song screen with beat lights and auto-scroll, fit to one screen in one or two columns, text size, light or dark, song notes | 19 to 29 | 760 to 1,160 | about 2.9 to 4.5 years |
| R2 App Store | Onboarding polish, owner admin, account deletion, backups, analytics, privacy texts, App Review | +3 to 4.5 | +120 to 180 | about 3.4 to 5.2 years |
| R3 Practice and feed | Tuner, own-audio player, ready marks, team feed and moderation | +5.5 to 8 | +220 to 320 | about 4.2 to 6.4 years |
| v1.1 | Backing band, chord lights on the beat, follow-the-leader, artist releases, song requests | +9 to 13 | +360 to 520 | after R3 |

- At 10 hours a week every time halves; at 20 hours it is a quarter, and R1 lands about 9 to 13 months after work starts.
- The metronome on every song screen adds about half a focused week to R1 for beat lights and auto-scroll; the click itself was already planned (Inference). Lighting up each chord on its beat would add about 2 to 3 focused weeks (Q16, Inference).
- Fit to one screen with columns, text size and light or dark add about 1 to 1.5 focused weeks to R1; song notes add about 0.5 to 1 (Inference).
- Gate before R2: the pilot criteria in section 5 pass, and 5 leaders outside the owner's church say they would use the app.

---

## 13. Risks

| # | Risk | Mitigation |
|---|---|---|
| 1 | At 5 hours a week, the first App Store release is years away | Three releases; the owner's church keeps the web app meanwhile; revisit hours after R1 |
| 2 | Song licensing limits what can ship | Three-layer library; credits kept; legal check of the songwriter permission letter |
| 3 | Free competition (WorshipTools, Planning Center) | Lead with team practice, not charts; free for now |
| 4 | Running a server with sensitive data (faith, prayer) | EU hosting, an access test for every server route, owner access logged, expiry, legal check |
| 5 | Hosting costs with no income | Free allowances on Cloud Run and Neon; a 1 euro budget alert; pay only when use grows |
| 6 | Charging later disappoints churches | No "free forever" promise; early churches get offer codes |
| 7 | Demand unproven | Interviews before R2 |
| 8 | Name "Praise Everywhere" is generic in search | Subtitle carries the search words; trademark check before R2 |
| 9 | A Swift server is more code than a hosted backend | One API contract generates the server and app code; Supabase's free plan stays the fallback (source 32) |
| 10 | Free hosting is slow after idle time or changes its terms | The app shows stored data at once; nightly backups; a database that can move to any Postgres host |

---

## 14. Decisions

**Taken by the owner**

- Name: Praise Everywhere.
- Prayer and devotions: inside this app, team members only.
- Build from scratch; do not touch the Worship Lineup web app.
- A separate backend repository; `Praise-Everywhere` holds the iOS app (frontend). This replaces the round 2 question about iCloud (Q10).
- Free for now, with no limits. This replaces the round 1 answer to Q7.
- Not building yet: finalize this PRD, store it in `Praise-Everywhere` as `docs/PRD.md`, then use it to generate the design in Claude Design.
- Free monthly bill until there are many users; the backend in Swift, like the app (round 4, Q13).

**Round 1 answers**

| # | Question | Owner's answer |
|---|---|---|
| Q1 | Which scope should v1 have? | A, practice core; backing band in v1.1 |
| Q2 | "All Christian worship activities" means? | Every worship group in a church (several teams, one library) |
| Q3 | Who sees "ready" marks? | The leader and the whole team |
| Q4 | How big is the starter library at launch? | 30 public-domain hymns charted by the owner |
| Q5 | How do Android members join at launch? | Replaced: the web app answer conflicts with "don't touch worship lineup", so Android comes later |
| Q6 | Minimum age? | 16 and over; younger members after a legal check |
| Q7 | What does a church get before and after paying? | Replaced in round 3: free for now, no limits |
| Q8 | Hours a week for the build? | About 5 |
| Q9 | What should the vault hold? | Rename "WT Lineup 2.0" to "Praise Everywhere" and keep copies of the documents there; Idea.md unchanged |

**Round 4 answer**

| # | Question | Owner's answer |
|---|---|---|
| Q13 | Which backend technology? | A Swift server, the same language as the app, with a free monthly bill until there are many users. This draft uses Vapor on Google Cloud Run with a Neon Postgres database (assumption 12) |

**Open. The recommended answer is used in this draft until answered.**

| # | Question | Recommended answer |
|---|---|---|
| Q11 | What ships first at 5 hours a week? | Three releases: your church on TestFlight, then the App Store, then practice tools and the feed |
| Q12 | Do the owner's church songs move from Worship Lineup? | No. They are imported from the church's own SongSelect chord sheets (PDF), which hold the same songs; nothing in Worship Lineup changes or is read |
| Q14 | What is the backend repository called? | `praise-everywhere-backend` |
| Q15 | Who can add songs to a church's library? | Leaders and church admins; members ask for songs through song requests in v1.1 |
| Q16 | While the metronome plays, how does the chart follow the beat? | Beat lights and auto-scroll in v1. Lighting up each chord on its beat comes in v1.1 with the backing band, which needs the same beats per chord |
| Q17 | Who sees a note added to a song? | Only its author; a leader can share a note with the team on a lineup song |

---

## 15. Assumptions

1. The App Store subtitle is "Worship team chords & practice" (30 characters, the limit), so search finds the app despite the generic name.
2. The team's iPhones and iPads can run iOS and iPadOS 27.0, the minimum version (not checked). The app is built with Xcode 27.1, so devices already on 27.2 run it too; raising the minimum to 27.2 is a one-line change once Xcode 27.2 is released.
3. Each hymn takes the owner 15 to 30 minutes to chart, so 30 hymns take about 8 to 15 hours.
4. Prayer requests expire after 30 days unless the author keeps them.
5. No start date is set; release times count from the day work starts.
6. "Free for now" means no paywall, no member limit and no purchase screens in v1.
7. The church's songs come from its SongSelect chord sheets, not from the old app, so nothing of the old app is read or touched (Q12).
8. Chord code is written from scratch. The old web app's chord tests may be read as a checklist; no code is copied.
9. Effort figures rebuild the technical research's 20 to 30 focused weeks for a fresh app and backend.
10. The design follows Apple's standard iOS look unless the owner gives Claude Design a style.
11. Sign in with Apple alone is enough for v1, because every iPhone and iPad user has an Apple Account. Email codes need an email-sending service, so they come with Android.
12. The free hosts are Google Cloud Run (server, Netherlands) and Neon (database, Frankfurt). A card on file with Google is acceptable. Another free Swift host would change only the backend plan.
13. A key change in the library is personal. In a lineup the leader's key is the team's key, and a member's own key shows a "Not the team key" badge. Capo, lyrics only and text size are always personal.
14. Column choice, fit, text size and notes visibility are personal and remembered per song. Light or dark is chosen per device, so a phone can be light while the stage iPad is dark.
15. The smallest text size Fit may use is 14 points by default, adjustable in Settings. It needs checking on a music stand at the owner's church.

---

## 16. Not established

- Whether worship leaders would pay later, and how much.
- What the Dutch CCLI licence covers for chord charts.
- Trademark and domain availability for "Praise Everywhere". An App Store title search found no app with the name (source 31).
- Whether songs bought from the iTunes Store can be loaded into the own-audio player from the Music library, or only as files.
- How a backing band generated from a chart sounds for worship styles.
- Whether the owner, as server operator, is a controller or a processor of church data under GDPR (legal check).

---

## 17. How Idea.md maps to this PRD

Of the 30 use cases in Idea.md:

- **24 ship in v1 as written.**
- **5 ship in v1 in a new shape:**
  - The song list with chords becomes church libraries plus the starter library.
  - Automatic Do Not Disturb becomes stage mode plus a Focus filter.
  - Spotify play-along becomes open-in links plus the own-audio player.
  - The leader's karaoke key change and the backup's minus-one become the own-audio player with key change; vocal removal comes later.
- **1 moves to v1.1:** news of new songs from Christian artists becomes new releases from artists in the church's library.

Members on Android, which Idea.md does not name, come after v1 (6.3).

---

## 18. Sources

1. Faith Communities Today 2020 (Hartford Institute): https://hirr.hartfordinternational.edu/wp-content/uploads/2024/11/A-Portrait-of-the-2020-Faith-Communities-Today-Study-Article-Theology-Today.pdf
2. Planning Center pricing: https://www.planningcenter.com/pricing
3. Charts by WorshipTools: https://apps.apple.com/us/app/charts-by-worshiptools/id1511797596
4. OnSong pricing: https://onsongapp.com/pricing/
5. Worship Online: https://worshiponline.com/worship-team-apps/
6. MultiTracks subscriptions: https://intercom.help/multitracks/en/articles/8106819-playback-subscriptions-explained
7. Moises: https://apps.apple.com/app/id1515796612 ; Ultimate Guitar: https://apps.apple.com/app/apple-store/id357828853
8. Worship Drummer: https://worshipdrummer.app/
9. iReal Pro: https://apps.apple.com/us/app/298206806
10. RevenueCat, State of Subscription Apps 2026: https://www.revenuecat.com/state-of-subscription-apps
11. Planning Center Music Stand review: https://learnofchrist.com/resources/planning-center-music-stand
12. StatCounter mobile OS share, Netherlands, September 2026 (Android 68.16%): https://gs.statcounter.com/os-market-share/mobile/netherlands
13. Apple App Review Guidelines: https://developer.apple.com/app-store/review/guidelines/
14. CCLI SongSelect: https://ccli.com/global/en/songselect
15. Apple, SetFocusFilterIntent: https://developer.apple.com/documentation/appintents/setfocusfilterintent
16. Apple, AVAudioUnitTimePitch: https://developer.apple.com/documentation/avfaudio/avaudiounittimepitch
17. App Store Connect, offer codes: https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-subscription-offer-codes
18. Apple Small Business Program: https://developer.apple.com/app-store/small-business-program/
19. Spotify quota modes: https://developer.spotify.com/documentation/web-api/concepts/quota-modes ; extended access criteria: https://developer.spotify.com/blog/2025-04-15-updating-the-criteria-for-web-api-extended-access
20. On-device song splitting (HTDemucs Core ML): https://huggingface.co/schism-audio/htdemucs-coreml
21. Skip open sourced: https://www.infoq.com/news/2026/01/swift-skip-open-sourced
22. Apple forums, Apple Music DRM: https://developer.apple.com/forums/thread/94329
23. Apple forums, playback rate with ApplicationMusicPlayer: https://developer.apple.com/forums/thread/729451
24. YouTube API developer policies: https://developers.google.com/youtube/terms/developer-policies
25. PraiseCharts Terms of Service (1.3, 7.1): https://www.praisecharts.com/company/terms-of-service
26. PraiseCharts product licence for administered artists: https://help.praisecharts.com/article/203-how-can-i-get-a-license-to-use-music-from-an-artist-that-praisecharts-administers
27. Duke Public Domain Day 2026: https://web.law.duke.edu/cspd/publicdomainday/2026/ ; UMC on public-domain hymns: https://www.umc.org/content/ask-the-umc-how-can-i-identify-public-domain-hymns
28. 17 U.S.C. 1202: https://www.law.cornell.edu/uscode/text/17/1202 ; EU Directive 2001/29/EC Article 7: https://www.legislation.gov.uk/eudr/2001/29/article/7
29. TelemetryDeck: https://telemetrydeck.com/comparison/mixpanel-alternative/
30. ChordSheetJS licence (GPL-2.0-only): https://www.npmjs.com/package/chordsheetjs
31. App Store title search via the public iTunes Search API, US store, 2026-10-27 (technical research).
32. Supabase pricing (free projects pause after 1 week of inactivity, so a weekly-used app stays up; no backups on Free; Pro from $25 a month): https://supabase.com/pricing
33. Apple Human Interface Guidelines, Accessibility (minimum control size 28 by 28 pt on iOS and iPadOS; text that can enlarge to at least 200%): https://developer.apple.com/design/human-interface-guidelines/accessibility
34. Google Cloud Free Tier, Cloud Run (2 million requests, 180,000 vCPU-seconds and 360,000 GB-seconds a month; a billing account is required; free outbound data from North America only): https://docs.cloud.google.com/free/docs/free-cloud-features
35. Neon pricing, Free plan (1 GB per project, 100 compute-hours a month, sleeps after 5 minutes idle, no credit card): https://neon.com/pricing ; Neon regions (Frankfurt): https://neon.com/docs/introduction/regions
36. Cloud Run locations (`europe-west4`, Netherlands): https://docs.cloud.google.com/run/docs/locations
37. Vapor, a Swift server framework; JWT guide with Sign in with Apple token checks: https://docs.vapor.codes/security/jwt/
