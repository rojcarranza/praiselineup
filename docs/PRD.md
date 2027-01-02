# PraiseLineup: Product Requirements Document (v2)

Status: approved 2026-12-27

| | |
|---|---|
| **Product** | PraiseLineup (formerly named Jubal, Play Skillfully, Praise Everywhere and "WT Lineup 2.0"). |
| **Platforms** | iPhone and iPad, native. A web app and Android come later, on the same server. |
| **Owner** | Roj Carranza |
| **Where it stands** | Requirements A to N are built and on TestFlight, except where a line says "not built yet". PraiseLineup is free for now: no purchase and no song limit, and payments are not decided (section 9). |
| **Date** | 2026-12-27 (round 10: 2026-11-02; round 7: 2026-10-27) |
| **Repositories** | `rojcarranza/praiselineup`: the iOS app (frontend) and this PRD. `rojcarranza/praiselineup-backend` (Q14): the Swift server. The owner renamed both on GitHub. |
| **Companions** | [DESIGN-BRIEF.md](DESIGN-BRIEF.md), the brief for the design team; the wireframe [redesign/wireframe.html](redesign/wireframe.html); [TECH-SPEC.md](TECH-SPEC.md) (iOS app); the backend tech plan, `docs/TECH-SPEC.md` in the backend repository |
| **Relation to Worship Lineup** | Built from scratch. The Worship Lineup web app and its database stay untouched and keep serving the owner's church until this app replaces them. |
| **Next use** | The reference for what the app does today and what is planned. |

Labels used in this document:

- **Fact** statements come from a source listed in section 18.
- **Round 8**, **round 9** and **round 10** are the owner's answers of 2 November 2026 on the plans PRE-95, PRE-96 and PRE-98 (section 14).
- **Inference** marks a judgement, a proposed target or an estimate.
  It is not a sourced fact.

---

## 1. Summary

PraiseLineup is the app where a musician **practises the songs they play next, in the right key and tempo**, plays them from an offline stage view, and stays in step with the people they play with.
A person starts in one of three ways:

- **Just me:** your own songs, charts, a click, a tuner and stage mode.
  No account needed.
- **A band:** shared songs and setlists, gigs and rehearsals with a place and one or more sets, and a feed for announcements, notes and song requests.
- **A church team:** everything the app already does for worship teams: This Sunday, the rota, CCLI details, SongSelect import, devotions and prayer requests.

One person can be in any number of bands and churches.
With two or more groups, the **Home** tab lists every group's dates, soonest first.

- Free for now: no purchase, no song limit and no subscription.
- Anyone joins any group free, and churches stay free.
- Signing in syncs your own songs between your devices.
- A native iPhone and iPad app, with its own backend in a separate repository, written in Swift like the app.

The name comes from a Bible verse but does not shut out players who are not in a church.
The owner asked for a name "related in the bible but can be applicable to others" (round 8).

Charts and setlists alone are free elsewhere, so they are the container, not the pitch (Inference).

---

## 2. Problem

**What hurts**

- Small worship teams and bands prepare from scattered charts, video links and group chats.
- Musicians practise alone, often in the wrong key or tempo, from different versions of a song.
- The leader cannot see who is ready until the run-through.
- Playing from a phone means notifications, a screen that sleeps, and charts that fail to load on weak Wi-Fi at church or at a venue.
- A musician who plays in a church and in a band keeps two sets of charts, often in two apps (Inference).

**Who feels it**

- Small churches.
  69% of US congregations have 100 or fewer weekly attendees, and the median is 65 (Fact, source 1).
- Their worship teams are a handful of volunteers who rarely pay for Planning Center, MultiTracks and Moises together (Inference).
- Small bands and solo players.
  Band tools charge by the month or by the person, and most solo tools sell only charts or only practice (Fact for the prices, section 4; Inference for the gap).

**Why now**

- The owner's team uses the Worship Lineup web app on iPads every Sunday.
  That proves the chart and setlist half.
- That web app serves one church, runs in a browser, and has no practice tools.
- The market has team planners and solo practice tools, but nothing joins "the next setlist" to "each musician's practice" for small groups (Inference from the competitor review, section 4).

---

## 3. Users

| Person | What they do in the app |
|---|---|
| **Solo player** | Keeps their own songs, practises with the click and tuner, plays an open mic from stage mode. Needs no account |
| **Band leader** | Starts the band, plans gigs and rehearsals with a place and sets, builds setlists, invites the band, posts announcements |
| **Band member** | Joins with a code, practises the band's setlists in the band's key, marks songs ready, posts notes |
| **Worship leader** | Builds the setlist, sets keys, tempos and arrangement, writes script notes, invites the team, posts announcements |
| **Musician** (guitar, keys, bass) | Practises in the set key, reads chords, capo and diagrams, tunes, writes notes |
| **Drummer** | Practises to the click at the set tempo, adjusts and saves tempos, writes notes |
| **Vocalist** (lead and backup) | Reads lyrics only, and practises in the set key with the click, the band or a recording |
| **Church admin** | Manages the serving rota and the church's members, calendar link and name |
| **App owner** (Roj) | Announces updates, blocks access, switches features on, reads anonymous usage counts, from admin screens inside the app |

One person can hold several of these at once.
In the sample content Ruth plays drums in her church's Sunday band and in a band called The Wanderers (section 7.5).

The app is free for now, for everyone (section 9).

---

## 4. Positioning

**One promise:** your songs, in your key, ready to play.
For a church team that still means: practise this Sunday's setlist, together.

What the competition does (Fact unless marked, sources 2 to 9 and 38 to 44):

| Product | What it covers | Price |
|---|---|---|
| Planning Center Services + Music Stand | Church planning, Sunday charts | Services free to 5 members; Music Stand $5 a month add-on |
| Charts by WorshipTools | Sunday charts | Free, unlimited musicians |
| OnSong | Charts for one musician, or a group | $29.99 or $59.99 a year; Group $48 a person a year |
| BandHelper | Band setlists, charts and gigs | Solo $16 a year; 2 to 5 people $40 to $80 a year |
| Worship Online, MultiTracks RehearsalMix | Team practice on their own catalog | Up to $150 a month; per seat |
| Moises, Ultimate Guitar Pro, iReal Pro | Solo practice | About $20 to $60 a year, or $21.99 once for iReal Pro |
| forScore, Set List Maker, SongbookPro | Charts and setlists for one player | $24.99, $19.99 and $5.99 once |
| Worship Drummer | Drummer click and practice | Not yet released |

The gap (Inference): one app for your own songs and every group you play in, with team practice on the group's own songs in any key; free for churches, and free for everyone for now.

What PraiseLineup is **not**:

- Not a public chord library of current songs, worship or otherwise (licensing, section 8).
- Not a lessons app.
  It holds the songs you play; it does not teach an instrument (risk 12).
- Not a streaming player or a play-along app.
  It can play your own Spotify or Apple Music recording while you read the chart, and the chord light follows only the click.
- Not a public social network (the owner chose feeds inside a group only).
- Not a projection system for the congregation.
- Not a change to the Worship Lineup web app (the owner's decision).

---

## 5. Goals and success criteria

All targets below are proposed (Inference).
The benchmarks behind them are Facts.

**Pilot: the owner's church, 8 Sundays after its TestFlight release (R1)**

- [ ] Every active team member with an iPhone or iPad joins within 30 days.
- [ ] 8 of 8 Sundays run from the app with zero chart load failures, including with Wi-Fi off.
- [ ] The leader publishes a setlist from library songs in under 5 minutes.

**Public: first 6 months after the App Store release (R2)**

- [ ] 50 churches use the app in a typical week.
- [ ] Crash-free sessions at 99.5% or better, App Store rating 4.5 or better.
  Contrast: Planning Center Music Stand reviews report crashes (source 11).
- [ ] No personal data in analytics.
  The usage dashboard shows counts only.

**Practice: 8 weeks after practice tools ship (R3)**

- [ ] At least 70% of scheduled members at the owner's church mark every song in the setlist "ready" before Sunday.
- [ ] At least 30% of active members in all churches open a practice tool in a typical week.

**PraiseLineup: 6 months after piece 6 ships (section 12)**

- [ ] 10 bands play a gig from stage mode.
- [ ] No one sees a purchase screen.

**Business:** none for now.
The app is free so that real users can use it first.

---

## 6. Scope

Requirements A to H are version 1 for church teams: scope A, the practice core (owner's answer, Q1).
Requirements I to N add the PraiseLineup shape, one per build piece (6.2, section 12).
Where I to N change A to H, the later requirement wins.
Requirements are P0 unless marked.
Everything is free for now: nothing is sold and there is no song limit (section 9).
Section 6.6 lists what must always hold.

### 6.1 Version 1: church teams

These requirements now describe a group whose kind is church.
Bands, Just me and several groups at once come in 6.2.

**A. Accounts, church and teams**

- Sign in with Apple or with Google, needed only to start or join a group.
  A person who already has an account can sign in from the first screen or from Settings.
  One sign-in sheet offers Apple first and Google under it; the two are separate accounts until linked in Settings (PLS-265), and Settings says which one(s) is/are in use.
  Just me needs no account (I).
  Email one-time codes come with Android, because they need an email-sending service (assumption 11).
- Profile (PLS-569): a signed-in person's row at the top of Settings shows their avatar (photo or initials), name, group and role, and opens Profile, where they change their name and photo.
  The name is one for every group, trimmed, 1 to 80 characters, may match another member's, and a word the feed's filter refuses holds it back.
  It is saved on the server (PATCH /me) and needs a connection.
  After a rename the person keeps their parts on dates, their posts and the teammates they blocked, and a teammate's phone does the same at its next sync.
  While the name is the server's default "Member", the row reads Add your name and joining or starting a group asks for it once.
  A photo is optional: Choose photo opens the system picker (no permission asked), the person moves and scales it inside a circle, and it is saved square at 512 x 512 pixels on the server for every group; teammates see it in place of initials wherever their avatar shows, except stage mode, the widget, the Live Activity and notifications.
  Remove photo takes it back to initials.
  A teammate the person blocked, a name shared by two members and a person without the app show initials.
- A leader creates a church, enters its CCLI licence number (optional) and names its team, such as "Sunday band" (owner's answer, Q2).
  More than one team in a church is not built yet.
- Invite by link or code, sent through Messages, email or any app.
  Roles inside the church: church admin, leader, member.
  People who join are members, and an admin who hands the church over becomes a leader.
  Changing a member's role otherwise is not built yet.
- Minimum age 16; the person confirms their age when they start or join any group (owner's answer, Q6; I).
- A church admin can hand the church to another member.
- Delete my account, inside the app (App Store rule 5.1.1(v), source 13).
- Acceptance:
  - [ ] A new leader goes from download to a church with an invite link in under 3 minutes.
  - [ ] A member of church A can never read any data of church B (checked by backend tests, not only the app).
  - [ ] Account deletion removes personal data and keeps the church's songs and setlists.

**B. Song library**

- Each church has a **private library**.
  Copyrighted songs never leave it.
  Each person also has songs of their own, and every other group has its own library (I, L).
- A **starter library** of 1182 public-domain and Creative Commons (CC BY 3.0 and CC BY 4.0) songs from approved lists (the 105 of PLS-341, the 4 of PLS-724, the 290 of PLS-708 batch 1, the 292 of its batch 2, the 10 of PLS-726, the 389 of its batch 3, the 87 of its batch 4 and the 5 of PLS-725 that became free on 1 January 2027) is visible to every user.
  The eight songs the owner bundled first (five hymns and three traditional folk songs) left it in PLS-445: no list offers them, and a Sunday or setlist that already uses one still plays it (I).
- **Add song**, one button in the Library tab, offers:
  1. Pick from the Songbook.
  2. Import a chord sheet from Files (PDF, Word, text, ChordPro or OnSong; one file, several or a whole folder), from Photos, by scanning paper with the camera, or by pasting.
     A review lists the songs before anything is saved, one song per CCLI number (several keys of one song become one song), marks songs already in the library they are saved to (the group picked under Add to, or your own songs; a song in another library, the Catalog or the Songbook is not one of them), and names any file the app could not read fully, which is never saved with chords missing.
  3. Create a song: write it in the chord editor, with a live preview of the chart, or combine songs.
- A new person starts with no songs and the **Songbook** switch off (PLS-923).
  They pick the Songbook songs they want (kept in the order picked; Start over erases them) or add their own, and a band or church leader picks Songbook songs into the group's library as the group's own songs.
  People who already had the switch set keep it.
  The switch in Settings, in a Library group, puts every Songbook song in the lists, with a "Songbook" badge (a sheet music icon); off, only the songs the person picked are there.
  The switch follows the sign-in, so flipping it once changes every device.
  A Sunday or setlist that already uses a starter song still plays it.
- A copied text opens the one editor and a copied picture or PDF starts an import (J), a person can share a chord page from Safari or Chrome (J, PLS-689), and with several groups the app asks where a new song goes: your own songs or one of your groups (L).
- Leaders and church admins add songs to a group's library; members ask for songs through song requests (Q15).
- Today only leaders and church admins change a group song for everyone; a member's changes to a chart stay their own.
  A member's Add song makes a song of their own, kept apart from the group's songs (L).
- Not built yet: any member can change a group song's chords, key, sections and timing for everyone, as VISION.md says (the owner's answer, 27 December 2026).
- Every song keeps its credits: title, writers, copyright line, CCLI song number.
  The church's licence number is kept with the church; showing it on charts, and changing it, are not built yet.
- Search by title, artist and key.
  Archive instead of delete when a setlist uses the song.
  Revision history with restore.
- **Song tags** (PLS-330): the song editor gives a song tags such as Communion, Christmas or Fast.
  Each tag is a ChordPro `{tag: ...}` line in the song's chart, so it syncs, imports and exports with the chart and needs no server field.
  Each library and every sheet that picks a song from the library show one chip per tag; picked chips leave the songs that have every picked tag.
  Starter songs cannot be edited, so they carry no tags.
- **Source buttons**: a sheet that picks a song from more than one library (the setlist editor's Add from library, Combine songs' two song sheets and the Setlist sheet of someone who plays alone) has a button for each library under its search: All, the date's own group, Mine, the Catalog where the church has it, and the Songbook.
  Combine songs' sheets have only the libraries whose songs may go where the new song goes: never the Catalog, and a group only for a song added to that group.
  One is always picked, All first; under All each song ends with its library's mark, and the group's songs come first, then Mine, the Catalog and the Songbook, each A to Z.
  The search, the picked library and the tags narrow the songs together, and a search one library does not answer offers to search every one.
  Add from library keeps the pick while one setlist is planned; another date starts on All, and a group's songs are never offered for another group's date.
  A library with no song to offer has no button, and with one library left there are no buttons and no marks.
  The rules are the design system's SourceFilter page (`design-system/delivered/components/lists/SourceFilter.prompt.md`).
- Acceptance:
  - [ ] A leader adds a song by pasting ChordPro text and filling the credits in under 2 minutes.
  - [ ] An imported ChordPro file keeps its title, writers, copyright and CCLI lines as song details.
  - [ ] No screen shows a church's songs to another church.

**C. Charts: key, capo, lyrics only and chord diagrams**

The song page has Key, Capo, Click, Lyrics and Display under the chart.
Stage mode keeps only what is needed while playing.

- **Change key in two taps.**
  The Key button opens all 12 keys (the 12 minor keys for a chart in a minor key, such as Em, named as players write them: C♯m and G♯m, not D♭m and A♭m), with the chart's written key marked and a "Chart" button to go back.
  Up and down buttons move one semitone.
  Chords respell at once, with sharps or flats that suit the new key.
  If a recording key is set, a "Play in [key]" button moves the chart to the recording's key in one tap.
  A leader sets that Original key in the song editor by hand, from the 12 keys in the song's mode (minor keys for a song in a minor key), or taps "Find it from a recording": the app listens through the microphone or reads an audio file, matches the chart in all 12 keys and offers the best three, and nothing is kept until the leader taps one.
  The match is a guess; a live version or cover can sit in another key.
- **Capo.**
  Capo 0 to 11.
  The chart shows the shapes to play while the band's key stays the same, with a note such as "Capo 2: play G shapes, sounds in A".
- **Lyrics only.**
  One switch hides every chord, for singers.
  Section labels stay.
- **Tap a chord to see how to play it.**
  A sheet shows the guitar diagram: frets, finger numbers, open and muted strings, and barres.
  Swipe for other fingerings.
  With a capo, the diagram shows the shape played.
  - A Guitar, Ukulele and Piano switch at the top of the sheet picks the instrument.
    The device remembers it for the next chord tapped, across a relaunch, and for the diagram strip.
  - The ukulele (G C E A) shows its fingerings as the guitar does, swipe for others, and follows the capo the same way.
  - The piano shows the chord on two octaves of keys with each note named under it; a slash chord puts its bass lowest, drawn as a ring, with the chord above it.
    A piano has no capo, so with a capo on it shows the chord as it sounds and says so: "Capo 2: the G shape sounds as A."
  - All three work offline: the guitar and ukulele shapes are bundled and the keyboard is worked out from the chord.
  - Stage mode does not open diagrams; a tap turns the page.
    Diagrams in stage mode are not built yet.
- **Metronome on the chart** (owner's request, round 6).
  A Metronome button plays the click while the chords and lyrics stay on screen, so a guitarist practices with the beat while following the song.
  - Tempo and time signature come from the song, or from the setlist for a setlist song.
    Up and down buttons and tap tempo change it.
  - A slower tempo for learning is personal and remembered per song; it never changes the team's tempo.
  - Beat lights flash with each click, with beat 1 accented, so the beat is visible as well as audible.
  - A one-bar count-in before the first beat.
  - Auto-scroll: while the click plays, the chart can scroll by itself in time with the song, so the person's hands stay on the guitar.
    A tap pauses it.
    A scroll speed set per song is not built yet.
  - The click keeps playing with the screen locked (area F).
  - Where a song has chord timing, each chord lights up as it is played (6.3).
- **The whole song on one screen** (owner's request, round 7).
  Scrolling or turning pages is hard while playing, so every song screen tries to show the whole song at once.
  - **Fit to screen** is on by default.
    The app picks the largest text that shows the whole song, in two columns on every screen, stage mode included.
    On an iPhone it never enlarges a short song past 18 pt, the app's normal chart size; a song too long for 18 pt still shrinks to the smallest text size in Settings, then pages, and a smallest size above 18 pt wins.
    The 18 pt limit is the iPhone song page's; stage mode and iPad keep up to 30 pt.
  - **Columns:** Auto, 1 or 2 (PLS-585, owner's request: two columns by default on all devices).
    With Fit to screen on, Auto is two columns on every device, and three on a screen 900 pt wide or more where they give larger text.
    Auto takes one column instead where a word would break at the smallest text size or a column would be narrower than seven text sizes, where one column needs fewer pages, or where the second column would stay empty.
    A song set to 1 or 2 keeps it, and stage mode follows it too (it used to ignore the choice).
    The drummer's stage page and Edit chart stay in one column.
    With Fit to screen off, Auto is one scrolling column.
  - A section is never split across two columns unless it is longer than a column, or moving it whole would leave the column before it under a third full with the next column on the same page (the captain's report: a short Intro alone in a mostly empty column).
    A section that fits a column is never split across a page turn.
  - **Section names are coloured tags** (PLS-585, owner's request: make each section easy to see while playing).
    Every name on a chart is a tag, in capitals, bold, white on a block of colour by kind: verse blue, pre-chorus violet, chorus and refrain pink, bridge brown, every other name grey.
    The kind comes from the name's first word in English; the name is always written, so colour is never the only sign.
    A section that continues in the next column or page starts there with a paler tag and "continued".
    A repeat shows the tag, the repeat sign and "again".
    Tags show on the song page, stage mode, the song editor preview and Combine songs.
    The fit measures their height, and a size at which a name is wider than its column does not fit.
  - Repeated sections print once, then show as one line such as "Chorus again", so more fits.
    Printing repeats in full is not built yet.
  - Lyrics only and hidden notes free space, and the fit recalculates.
  - Text never goes below the smallest size the person sets in Settings (assumption 15).
    A song that still does not fit uses pages turned by tap, pedal or auto-scroll.
    Where the credits do not fit under the song's last line, they take a page of their own.
    Where a page would be too short for even one of the song's lines (the largest text sizes on an iPhone), the song page scrolls the chart instead, so nothing sits under the page dots.
- **Text size.**
  A− and A+ in Display make the text smaller or bigger in one tap.
  The size is remembered for that song, and Fit turns off for that song until the person turns it back on.
- **Light or dark.**
  Settings offers Automatic (follows the iPhone or iPad), Light or Dark.
  Stage mode looks the same as the app by default (Same as app, in the chosen light theme), and has its own choice, Dark or Light, so a musician can keep a dark stage with a light app.
- **Notes in songs** (owner's request, round 7).
  - Tap a line or a section heading to add a note of up to 300 characters, such as "softly here" or "stop on beat 4".
    A note at the top of the song is not built yet.
  - Notes show beside their line in a different colour from chords and lyrics.
  - **Show notes** in Display hides every note on the song page, and shows them again.
  - Notes are private.
    A leader who opens a song from the next date can share a note with the team.
- **Drawn notes** (owner's request: mark chord changes on the chart by hand during practice, as on a printed sheet).
  - Apple Pencil draws on the chart at once; a finger draws after tapping Draw in the song page's top bar, which also shows Apple's pen, marker, eraser, lasso and colours.
    Done (the Draw button, now a tick) puts the tools away.
  - Apple's tools float at the bottom of the screen, where the dock sits (on an iPad the palette, on an iPhone a pen button that opens it), so while Draw is on the dock moves up under the top bar and Key, Capo, Click, Lyrics and Display stay in reach; Done puts it back under the chart.
    On an iPhone the pen button sits over the tab bar's first tab, so while Draw is on the tab bar starts beside the button, or ends beside it when the person drags the button to the bottom right corner, and Home, Library, Tools and Groups stay in sight and can be tapped; Done gives the bar its whole width back.
  - While Draw is on the top bar reads Undo, Redo, Clear drawing and Done; the other top bar actions return on Done.
    Undo and Redo step back and forward through the person's own drawing, one touch of a tool a step (one line, one eraser rub, one lasso move, one Clear), at least 50 steps, back to how the drawing stood when the song page opened.
    The steps stay on the device, are kept for each key, capo and lyrics view so a change of any of them and back still undoes, and end when the song page closes; they are never sent.
    Clear drawing asks first, removes every mark of the person's own in that key, capo and view on every page as one step, and Undo brings it back, including its Share drawing setting.
    On an iPad, Apple's tool arrows run the same Undo and Redo.
  - Ink sticks to the chord or word it was drawn over, so it follows its word when the text size, columns, Fit or screen change the layout.
    Ink takes no room in the fit.
    When a leader changes the team's chart, every drawing on it stays by its word on every device, the person's own and the ones shared with the team, whoever changed it and whichever device hears of it first.
    A drawing whose line is taken away stands at the start of its section, one whose section is taken away does not show, and either is back by its word when the leader puts the line back, unless the person drew on that drawing since.
  - A drawing belongs to the key, capo and view (chords or lyrics only) it was drawn in.
    In another key the chart shows a "Drawn in G · back to G" badge that returns in one tap.
    When a leader corrects only the name of the song's key and no chord moves, the drawing stays on the chart.
  - The Show notes switch hides drawings with the typed notes, and shows them again; Draw brings them up to draw on meanwhile.
  - Stage mode shows drawings and never draws, so taps and pedals still turn pages.
  - In a group, a drawing follows the person to their other devices: it goes to the server as a song note, private to them.
    A leader opening a song from This Sunday can turn on **Share drawing with the team** in the Display sheet (Q17's rule); everyone playing that Sunday then sees the drawing under their own ink, in the key it was drawn in, with the leader's name, in stage mode too, until the leader turns it off or the song leaves the lineup.
    Without a group, drawings stay on the device.
- **Diagram strip.**
  An optional strip above the chart shows every chord in the song, spelled for the key and capo this person plays in; chords they struck through are left out, and lyrics only and Edit chart hide the strip.
  The Chord diagrams switch in the Display sheet turns it on for one song and is remembered per song.
  It draws each chord for the instrument picked in the chord sheet or by My part in Settings: guitar, ukulele or piano.
- **Song order (PLS-750; on for everyone since 0.6.0).**
  A line under the song's title shows the order the song is played in as section names joined by arrows, such as Intro → Verse 1 → Chorus → Verse 2 → Chorus → Bridge, as a guide; a section played twice in a row is one name with its count (Chorus ×2).
  It is the order the chart is written in, each repeat where it is written, until the team agrees on another; while a recording times the song, it is the order the recording sings, which the click and the chord light follow.
  A tap opens Song order, one row for each time a section is played; while a recording times the song it opens on the recording's order, headed "As the recording sings it" until the person changes it.
  A person who may change the song for the group (their own songs, or a group's songs for its leader) drags the rows into another order, adds a section again, takes out an extra time of a section played more than once, or goes back to the written order, and saves: the order goes into the chart for everyone in the group, kept as a version of the song, and the click, the band and the chord light play it.
  Every section stays in the order at least once.
  Everyone else reads it with a line saying why they cannot change it; the Songbook's and the catalog's songs keep their written order.
  Stage mode shows the saved order under its title (the team's, else the written one), whatever a recording sings.
  The Song order switch in the Display sheet (On every song) turns it off on every song on this device; it is on until turned off.
  Lyrics only keeps it; Edit chart hides it.
- **Song progress (PLS-975; on for everyone since 0.6.0, signed in or not).**
  Each song carries the person's own progress mark: Learning, Can play or By heart.
  It is private, like capo and text size: leaders and teammates never see it, and it follows the person to their other devices with their other song settings.
  The end of the song page's chart shows Your progress with the three marks; a tap sets one, and a tap on the chosen one clears it.
  In a narrow column the three marks are one menu.
  While the person's practice tempo is below the song's tempo (the date's tempo for a setlist song), a line under the marks reads it against the song's, such as 64 of 72 BPM.
  No other numbers, scores, streaks or percentages (7.1).
  Marking a song ready for a date offers Can play in one tap in the marks' place, with a close button, only while the song is unmarked or Learning; reaching the song's tempo on the tempo ladder offers it the same way.
  The app never lowers a mark by itself.
  Library and This Sunday song rows show the mark as a small label under the song's line; a song with no mark shows nothing.
  Stage mode shows nothing of it.
- **Loop a section and the tempo ladder (PLS-751; on for everyone since 0.6.0, signed in or not).**
  While the song page's own click or band plays, a tap on a section's tag still moves the chord light there, and a Loop <section> button shows over the dock for 5 seconds (with VoiceOver it stays).
  The click's bar folds away as the button comes, so the button sits right over the dock and stays where it appeared for as long as it shows; while it shows, a bar brought back with the Click button stays up too (issue #1038).
  Loop plays that section over and over: the click, the band and the light go back to its first beat at its end with no gap, and a panel over the chart shows the section, the pass and a close button that plays the song on from the next bar.
  Another tag moves the loop there; stopping the click, another song or leaving the page ends it.
  The Tempo ladder switch on the panel starts the click at 80% of the target tempo (the song's tempo, or the date's tempo for a song opened from a date), or at the person's own practice tempo when that is already between 40 BPM and the target, and raises it 2 BPM after each pass played through, up to the target.
  A large Again button, or a page-turner pedal press, keeps the tempo for one more pass after a mistake; Ladder settings sets where it starts (40 BPM to the target) and how much each pass adds (1 to 10 BPM).
  Each tempo the ladder plays is kept as the person's own practice tempo for the song, so the next session starts where this one reached; the team's tempo never changes.
  With song progress on, reaching the target offers Can play.
  Stage mode never loops.
- **Nashville numbers.**
  The Nashville numbers switch in the Display sheet shows each chord as its number in the song's written key ("4", "6m", "5/7"), on the song page and in stage mode.
  Numbers stay the same in any key or capo.
  The switch is remembered per song on this device.
  Edit chart and the chord sheet keep the chord names.
- **Who sees a change** (assumption 13):
  - In the library, a key change is for that person's view only.
  - In a setlist, the leader's key is the team's key.
    A leader changing it from the chart picks "For the team", which updates the setlist like the setlist editor does, or "Just for me".
  - A member's own key on a setlist song shows a "Not the team key" badge with one tap back.
    In a band it reads "Not the band's key" (7.7).
  - Capo, lyrics only, diagrams and text size are always personal and remembered per song.
- Acceptance:
  - [ ] Changing the key takes two taps: Key, then the new key.
  - [ ] Transposing a test set of songs through all 12 keys spells every chord correctly (sharps or flats follow the key).
  - [ ] Capo 2 on a song in A shows G shapes and G-shape diagrams.
  - [ ] Tapping any chord in the starter songs shows its guitar diagram, offline.
  - [ ] The chord sheet shows the same chord on ukulele and piano too, offline, in every key and with a capo; the instrument picked is kept for the next chord and the diagram strip.
  - [ ] From a song page the click starts in one tap at the song's tempo and time signature, with the chart still readable; in stage mode the click is the drummer's.
  - [ ] A personal practice tempo for a setlist song does not change what the drummer or the rest of the team hears.
  - [ ] With the practice loop on, a looped section plays again from its first beat with no gap, and the tempo ladder climbs 2 BPM a pass from 80% of the target, holds one pass after Again, and stops at the target.
  - [ ] Every starter hymn of up to five verses fits on one iPad screen held sideways, without scrolling, at the default smallest text size.
  - [ ] Text size changes in one tap and is remembered for that song.
  - [ ] Turning Show notes off hides every note on a song, and the fit recalculates.
  - [ ] A private note is never shown to anyone else.
  - [ ] A guitarist's personal capo does not change what the drummer or vocalist sees.

**D. Setlists and schedule**

- Build a setlist from the library: song order, and per song the key, tempo, time signature, notes and reference links, plus the leader's script note.
  The order of a song's sections is set on the song (Song order) and is the same for every date.
  A date keeps the key, tempo and time signature it was planned with, also when a leader later changes the song's own in the library, and everyone in the group reads the same.
  A corrected key name is the one exception: where a leader changes the name of a song's key and leaves its chords, such as G corrected to Em, every date planned with the song, passed ones too, takes the corrected name and keeps its chords.
  A date a leader set to another key keeps its chords as well, and its key takes the name that goes with them, such as A corrected to F♯m; so do each singer's saved key and the key a person keeps for themselves.
  Nobody is asked and nobody publishes again.
  The same holds when the owner corrects the key name of a licensed catalog song, for every group that plays it and also for a change a phone had not sent yet.
- **Singers' keys** (PLS-328).
  A song keeps the key each singer leads it in, such as "Anna: G, Ruth: B♭".
  A leader sets them in the song editor, picking from the group's people, and they travel in the chart like the Original key, so every device of the group has them, offline too.
  In the setlist editor, a song's row names the key of the person who leads the date (its Leader, or the Vocals player where no one is Leader, as in a band) while the setlist has the song in another key, and the song's sheet offers every saved singer's key, the leader's first and marked Leads, one tap from that date's key.
  Nothing changes until the leader taps, and the song in the library keeps its own key.
  Just me has no singers' keys.
- Reference links that open in Spotify, Apple Music or YouTube.
- **Setlist to an Apple Music playlist** (PLS-333).
  Under a date's setlist, one tap on Make Apple Music playlist saves the date's songs, in setlist order and set by set, as a playlist in the person's own Apple Music library, named after the group and the date.
  Each song takes the leader's Apple Music link, else the person's own pick in Listen, else Apple Music's match for its title; the sheet then lists where each song came from and names the songs Apple Music does not have.
  Tapping again for the same date updates that playlist instead of adding another.
  It needs an Apple Music subscription; Apple's permission sheet asks the first time.
- The first time a date is published, the people with a part get a notification.
  They are also told when a date moves or their part changes.
- Serving rota: who plays which role on which date.
- With Add my services to Calendar on, the dates a person has a part in appear in their own calendar with their role, and so do church events.
- For a band, a date is a gig or a rehearsal with a place and, if wanted, sets (M).
- Acceptance:
  - [ ] A drummer's saved tempo change for one setlist does not change the song's master tempo.
  - [ ] A new key, tempo or time signature for a song in the library leaves the key, tempo and time signature of every date that was planned with it as they were, on every phone in the group.
  - [ ] A corrected name for a song's key, the chords untouched, changes no chord on any date planned with it, on every phone in the group, also from a major key to a minor one.
  - [ ] A rota change shows in the member's calendar the next time their app syncs.

**E. Practice**

- Practice view for each setlist song: chart in the set key, click at the set tempo with a count-in, and the sections in the song's order.
- Tuner for acoustic and electric guitar, 4 and 5 string bass and ukulele, with Chromatic for any other instrument (screen 16).
- Own-audio practice player: removed (PLS-890).
  Most people have no recording files and did not find the tool; the song page covers practice.
  The app deletes the copies it kept.
- "Ready" marks: a member marks each song ready; the leader and the whole team see them (owner's answer, Q3).
- The evening before a date, a push lists the songs the member has not marked Ready yet (PLS-331).
  It has its own switch in Settings > Notifications.
- **Today's practice (PLS-751's plan; on for everyone since 0.6.0, signed in or not).**
  Home (This Sunday, Next gig, every group's dates or Practice) shows a Today's practice card under the next date with one or two songs to practise today.
  They come from the next date's songs not yet marked Ready, spread over the days left before it, so each gets its turn: a song never played or played longest ago comes first, at least one a day and never more than two.
  With several groups the date is Home's next date whose songs this device knows; a group this device never opened knows only how many songs its date has.
  With no date (Just me, or a band with nothing planned) the songs come from the ones the person marked Learning (song progress marks), else from their own setlist.
  A tap opens the song's page as the date plays it, ready to play.
  The card also shows this week's practice days against a weekly goal the person picks (1 to 7 days, Every day; 3 until changed), as one circle for each day of the week, starting on the first weekday of the person's region.
  A week short of the goal shows the count and nothing else: no warning, no streak and no score (7.1).
  The app logs practice by itself: a day counts once the click or the band plays on one song's page for 2 minutes in all that day (a section loop counts too, since it plays through the click).
  The log stays on the device, is never sent to the group or the server, and goes with Start over, or when somebody else signs in on the device; the same person signing in again finds it.
  An optional daily reminder at a time the person picks names today's songs.
  It has its own switch in Settings > Notifications, under Practice, off until the person turns it on; it never comes while stage mode runs or in the 3 hours before a date.
  After a trip to another time zone it keeps the hour of the place left until the app is opened again, and a person who leaves the app with stage mode still open gets none until they come back to the app.
- Acceptance:
  - [ ] A ready mark reaches the leader's app within a minute when both are online, and syncs later when offline.
  - [ ] The evening before a date, a member with a part gets one push naming the songs they have not marked Ready; a member ready for every song gets none.

**F. Sunday stage mode and metronome**

- Opens the setlist full screen, keeps the screen awake, large type, now and next song.
- Works with no connection for any setlist already on the device.
- Page turns by tap, swipe or Bluetooth page-turner pedal; holding Hold to exit leaves.
- The click keeps running with the screen locked and uses each song's tempo for that date.
  In stage mode it is the drummer's, and changes there never alter the team's tempo.
- Do Not Disturb: iOS does not let an app switch on a Focus.
  The app offers a "Stage" Focus filter (named "Worship" until round 10) and a one-time guided Shortcuts setup that turns the Focus on when the app opens (source 15).
- Acceptance:
  - [ ] With airplane mode on, every song of last Sunday's setlist opens in under 1 second.
  - [ ] The click stays in time for 10 minutes with the screen locked.
  - [ ] A Bluetooth pedal that sends arrow or page keys turns pages.

**G. Team feed**

- Posts inside a team only: announcements (leader) and posts (any member), a post being a devotion, a prayer request or anything else (task PLS-7).
  A band's feed holds announcements, notes and song requests, with no devotions or prayer requests (K).
- No reactions and no Pray button (task PLS-7).
  No public profiles, no posting outside the team.
- Safety (App Store rule 1.2, source 13): report a post, block a member, the leader removes posts, a published contact address, a word filter.
- Posts never expire: the author or a leader removes one (task PLS-7, the captain's answer: "No Pray button and no expiry anywhere").
- Acceptance:
  - [ ] A reported post is hidden from the reporter at once and appears in the leader's review list.

**H. Owner admin (inside the app)**

- Admin screens visible only to the owner's account.
- App-wide announcements shown as an in-app banner.
- Maintenance message and a minimum supported app version.
- Block a group (a church or a band).
- Feature switches, global and per church, so a feature can go to one church first.
- Counts only: groups, groups active this week, people, published dates and blocked groups.
- The licensed catalog (section 8): add a song, end a licence, remove a song.

### 6.2 PraiseLineup: Just me, bands and several groups

Agreed by the owner in rounds 8 to 10 (section 14).
Each requirement is one build piece in section 12.
All six pieces are built; Plus (N) is switched off, because the app is free for now.
Screen numbers point to 7.3.

**I. Start as Just me (piece 1)**

- The name PraiseLineup shows wherever a person sees the app's name: the home screen, Welcome, Settings and notifications.
  The App Store listing is in `docs/app-store/en.txt` and `nl.txt` for English and Dutch (assumption 25).
- Welcome offers Get started, I have an invite code and I already have an account (screen 1); the last signs in with Apple or Google and brings the person's groups back, creating nothing.
  Creating a church or band right after a sign-in that found groups opens them instead of making a new one.
  Get started opens How will you play?
  (screen 2) with Just me, With my band, With my church team, and Join with a code or link.
- Just me opens Practice (screen 25) with no sign-in, no age question and no network.
  Its songs stay on the device.
- On a new install, Just me first asks **What do you play?**
  (PLS-435): Guitar, Piano or keys, Ukulele, Bass, Drums, Vocals, or Skip.
  An answer picks the same My part tile Settings shows (PLS-600), so Bass stays Bass, and sets the chord diagrams' instrument for Guitar, Piano or keys and Ukulele; Skip changes nothing; the list has no Song leader.
  It opens Practice; Back starts nothing.
  A Just me player who reopens first run from Settings is not asked.
- **My part** (PLS-583, PLS-600): Settings shows icon tiles for Guitar, Piano or keys, Ukulele, Bass, Drums and Vocals, and in a church group also Song leader, with a line saying what the chosen part shows.
  One tap picks.
  Guitar, Piano or keys, Ukulele and Bass open the Chords screen (Capo included), Drums the Drums screen, Vocals the Vocals screen.
  Guitar, Piano or keys and Ukulele also set the chord diagrams' instrument; the chord sheet keeps its own switch and its choice holds until the part is changed again.
  Song leader is shown only in church groups (or once chosen) and asks what the leader holds, Guitar, Keys, Drums or Voice, and opens that instrument's screen (Guitar and Keys also set the diagrams).
  A My part saved before the tiles carries over: Chords is Guitar, or Piano or keys or Ukulele by the saved chord diagrams; Drums and Vocals stay.
  It stays on the device and is not part of the profile.
- You can add as many songs of your own as you like, with no count and no limit.
- A new player starts with no songs: they pick from the Songbook or add their own, and a switch in Settings lists every Songbook song.
- Songbook: 1182 public-domain and Creative Commons licensed songs (the eight bundled first left the list in PLS-445).
  Traditional folk songs' words get a copyright check before they ship (section 8).
- A Just me player keeps their songs when they later start or join a group.
- Starting a church and joining with an invite work as today, with signing in (Apple or Google) moved from Welcome to the step that starts or joins (screens 3 and 4).
- A returning person signs in with Apple or Google from Welcome or from Join with a code.
  Joining shows the group's name only after sign-in.
  Just me gets Practice, with one setlist, and Groups.
  The first eight starter songs are no longer offered; a setlist that already uses one still plays it.
- Acceptance:
  - [x] A first-run UI test for each start: Just me, band, church and invite.
  - [ ] Just me reaches Practice with airplane mode on and no Apple Account signed in to the app.
  - [x] A 31st song of your own saves like any other, and no purchase is shown.

**J. Paste chords and lyrics (piece 2)**

- Add song gains Paste in Import a chord sheet (screen 30, now the one song editor, which Write it also opens): text with chords on the line above the words, as copied from any chord sheet, becomes ChordPro, with a preview to check before saving.
  A copied picture or PDF of a chord sheet can be pasted too.
  A web address alone in that editor offers Read this page, which reads the chord page on the phone and fills the title and chart; the address stays in the box when the page cannot be loaded or has no chords.
- Labels such as "Verse 1" and "Chorus" become sections.
  A line of chords alone, such as an intro, stays a chord line.
- Share a chord page (PLS-649, PLS-689): PraiseLineup is in the iPhone share sheet for a web page from Safari or Chrome, for a link and for shared text.
  Its panel shows the song it read from the page (the title and artist from the page's title, the key the page states, the sections and the first section drawn as the chart draws it) with Add to (Mine and each group the person leads, the last pick ticked; no list when the person has one library) and waits for Save.
  The person stays on the chord page.
  Save hands the song to the app, which adds it on its next launch or return to the front with nothing shown; a group's song goes up at the next sync.
  Text the person selected on the page is read instead of the page, and the block with the most chord lines is the song, so menus, related songs and a lyrics-only copy stay out.
  A song the library picked under Add to already holds (same id or CCLI number) is marked and not saved again, and one that only another library holds is saved; a page with no chords says so and saves nothing.
  Chrome shares only the link, so the page is loaded once in a hidden web view, which needs a connection.
  It reads one page the person has open, one song at a time.
- Out of scope: a reader for one particular site; pages whose chords are pictures, PDFs or sit behind a sign-in; PDF, photo or file shares from other apps; many pages or links at once; keeping the page's address on the song.
- Acceptance:
  - [ ] Parser tests built from public-domain chord sheets put every chord over the right syllable.
  - [ ] A pasted song with no title asks for one before it saves.

**K. Bands as a kind of group (piece 3, needs I)**

Built.

- A group is a church or a band.
  Every existing church stays a church, with everything in it.
- Start your band (screen 24): band name, your part, "I am 16 or older", then the sign-in sheet (Apple or Google).
  No country and no CCLI licence.
- Words follow the group's kind everywhere a person reads them: titles, feed kinds, invites and push notifications (7.7), apart from the tab names, which are the same for everyone (7.2).
- A band's feed holds announcements, notes and song requests.
  Bands see no devotions, prayer requests, CCLI or SongSelect.
- A person sees every group they are in.
- "Setlist" replaces "lineup" in the app for a date's songs, churches included (7.7).
- Acceptance:
  - [x] Server access tests: a band member never reads another group's data.
    Migration tests keep every existing church row.
  - [x] A UI test starts a band, invites a member and posts a note.
  - [x] A band never shows CCLI, SongSelect, devotion, prayer or Sunday words.

**L. Several groups, one Home, joining and leaving (piece 4, needs K)**

Built.
A date on Home opens that date's page for any group.
Add song asks Mine or a group the person leads.

- One person can be in any number of groups.
  The app keeps each group's songs, dates and feed apart.
- The first tab is Home for everyone; its page follows the group: Practice for Just me, Next gig for a band, This Sunday for a church, and every group's dates for two or more groups (7.2).
  In round 10 the tab's name followed the group too; the owner's later choice of one name replaced that (section 14).
- Home with two or more groups (screen 27) lists every group's coming dates, soonest first, each tagged with its group's kind.
  Under Coming up, an Earlier list shows each group's last 2 dates before today, newest first, with the group and the song count, and an All earlier dates row opens every past date under month headings; a tap opens that date's read-only page.
  With no past date there is no Earlier heading.
- Library (screen 10) opens on the person's libraries: each group, Mine (under a name they choose) and Songbook (a sheet music icon), with one search across them.
  Add song asks where the song goes.
- Adding your song to a group gives the group its own copy.
  Example: the band plays its copy of Wayfaring Stranger in Dm, and your copy stays in Em.
- Groups (screen 32) lists your groups and offers Start a group (band or church team) and Join with a code.
  With one group, Groups opens that group's page, under its own title, and a + in the page's title bar offers Start a group and Join with a code.
- Join any group at any time with a code or link (screen 4).
  Joining is free.
- Leave from the group's Members page (screens 21 and 33).
  Your own songs stay.
  The group keeps its copies of songs you added.
  The group's songs, dates and feed leave the device.
  A group's only admin hands it to another member first.
  The last person in a group can leave, which deletes the group and its songs.
- iPad: the sidebar lists Home, Library, Tools and Groups, with each group by name under Groups when there are two or more, and Settings.
  Your name at the bottom also opens Settings.
- Acceptance:
  - [x] Sync tests with two groups: nothing from one group shows in the other.
  - [x] One person in a band and a church sees both groups' dates on Home, soonest first.
  - [x] Leaving a group keeps every song of your own and removes that group's songs, dates and feed from the device.
  - [x] A group's only admin cannot leave other members behind without handing the group over.

**M. Gigs, rehearsals and sets (piece 5, needs K)**

Built.
A leader types each set's name and length, and the app shows the songs' total beside it, counted at four minutes a song.
Stage mode shows the set and the song's place in it, with "After the break" before a set's first song.

- A band's date is a gig or a rehearsal, with a place, a start time and, if wanted, up to six sets (screens 28 and 29).
- A setlist can hold several sets, each with a name and a length, such as "Set 1, 45 minutes" (screen 8).
- Each group has its own list of parts.
  A church starts with six: Leader, Acoustic guitar, Keys, Drums, Bass and Vocals.
  A band starts with five: Vocals, Guitar, Bass, Drums and Keys.
- Stage mode runs through every set in order (screen 9).
- Acceptance:
  - [ ] Server tests store and return a date with a place and two sets.
  - [ ] A stage mode test plays across two sets without leaving stage mode.

**N. Plus, bought once (piece 6, needs I): built, switched off**

- The app is free for now.
  There is nothing to buy, no song limit and no Plus screen.
- Anyone who signs in gets their own songs synced and backed up on iPhone and iPad.
- A one-time Plus purchase is built and switched off (section 9).
  No payment work goes on until the owner decides.

### 6.3 Extras (built)

- **Backing band from the chart** (built, PLS-489, first piece): bass, drums and pad, made in code, follow the chart's chords in the person's key and the click's tempo, the iReal Pro model (source 9) without its recorded samples.
  They play from the song page's click, chosen in its Sound sheet (Band), in Straight 8ths, Ballad, Waltz or 6/8, with a switch for each player; the song plays once and stops.
  No recording is played, so no audio licence is needed (Inference).
  The pad on its own, held on each song's key, already plays in stage mode (screen 9), which has no band.
- **Chord lights on the beat** (built; Q16): while the metronome plays with the song's Auto-scroll on, the chord being played lights up and the chart follows it.
  A drummer's chart follows the chords without the switch.
  The light is on by default for a song whose chord lines nearly all have beats the chart holds (typed, or timed from the recording's timed lyrics) and off for a song whose beats are only guessed, because a guess does not match how songs are played; the person's own choice wins.
  The light and the chart's follow come only from the click, never from a recording playing in Listen.
  It uses the beats per chord that the backing band also needs, entered once in the song editor.
  A song with none entered gets beats guessed from its words (one beat a syllable, each line scaled to whole bars), shown in the editor to correct.
- Follow-the-leader page turns (built) apply to coming dates only: stage mode on a passed date (Practise in stage mode, screen 28) never joins them.
  A leader's page turns move every teammate's stage mode to the same song and page; with two leaders the first one in leads and a later leader follows, with a Lead the team button; a teammate who turns a page inside the leader's song keeps following, and one who moves to another song steps out until they tap Rejoin the leader; stage mode still works offline.
- New releases from the artists in your group's songs (Apple Music API): built.
  A person in several groups does not see it yet.
  A person in one church or band finds it on the group's first tab: under the setlist, New releases from your artists lists the albums and singles of the last 90 days by the artists named in the group's own songs (at most 12 artists, the ones with most songs first; starter songs and "Traditional" are left out).
  It reads Apple Music's public catalog and sends only the artist names; it needs Apple's permission but no subscription.
  Each row opens in Apple Music.
- "Request a song" button, to learn which songs to license first: built.
  A member (not a leader, not Just me) taps it at the top of the Feed, types a title and artist, and the request shows in the group's feed as a song request card that the whole group sees and the leaders act on; the sheet tells the member so.
  Leaders see it in the feed like any post; there is no leaders-only list.
- Sing-along versions in Listen, for people who stream: built.
  No app can take the singing out of an Apple Music or Spotify song, since neither gives the app its audio.
  Instead Listen plays a separate sing-along version of the same song (a backing track, karaoke track or the artist's own instrumental) from the person's own Apple Music or Spotify, inside the app with the chart on screen.
  The Listen sheet has a Recording / Sing-along choice; the sing-along choice searches three times (instrumental, backing track, karaoke), shows up to 10 versions, tags a key named in a title, and lists versions in the chart's key first, marked Your key.
  The person picks once per song, kept on the device.
  The song strip has a With vocals / Sing along switch that restarts from the beginning, since the recordings do not line up; with no sing-along pick it opens Listen on that choice.
  Stage mode keeps its one play control, which plays the version chosen last.
  Free for everyone.
  Measured with Apple's iTunes Search on the Dutch store, 33 of 39 widely sung worship songs had a sing-along version and 22 had versions in a choice of keys (Spotify was not measured).
  A song with none says so and names the backing band.
  The earlier idea of splitting a recording on the device (Meta's Demucs, 13.5 dB measured) is on the backlog, not built.
- Now and next on the Lock Screen (Live Activity): built.
  Stage mode starts it, each song change updates it, and leaving stage mode ends it.
  It also ends when the song it shows leaves the phone with its group, as when the person is removed from the group during the set.
  It shows the song and its key, the next song, and the place in the setlist, on the Lock Screen and in the Dynamic Island, and a tap opens stage mode.

### 6.4 Later

- A web app, on the same server.
- Android, on the same backend.
  A band needs every member in (round 9).
  Skip can reuse the Swift app code; it is free and open source since January 2026 (source 21).
  68% of Dutch mobile web traffic is Android (source 12).
- Church-wide space beyond events: the wider congregation in the app.
  Church events and the congregation's calendar link are built (section 6.4a).
- Licensed popular songs for every church (library layer 3, section 8): built behind the `licensed-catalog` switch, which stays off until the owner has a licence deal.
  No licence for it exists yet: PraiseCharts' terms say its music "cannot be shared with other churches" and its API grants no redistribution, so the owner has to ask a song provider or publisher for terms.
  The shape is a guess until those terms say how songs may be stored, shown and reported.

### 6.4a Church events

A church group (never a band) has church events: a title, a start, an optional end, a place and a note.
Leaders and church admins add, change and delete them on the Schedule; every member reads them on the Schedule and in Home's Coming up.
An event the server never took is only on the phone it was added on, so its person can delete it there also when they no longer lead.
They are kept on the device for offline use and sent like dates.
A new event sends a push that names only the church, muted with announcements.
With Add my services to Calendar on, church events are written to the calendar too.
A church admin turns on, renews or turns off a calendar link in Members; people who add the link see the events (no songs, setlists, parts or names), and leaders and church admins can share it.

### 6.5 Not building, and why

| Idea.md wish | Why not | Built instead |
|---|---|---|
| Play along with Spotify in the app (as a streamed source) | Development mode allows 5 users; wider access needs an organisation with 250,000 monthly users (source 19) | Open-in links; playing your own Apple Music, or Spotify remote playback for developer-mode accounts (5-account limit); sing-along versions; backing band |
| Change key of streamed songs | No audio access to Spotify or Apple Music tracks (sources 22, 23) | A sing-along version in another key where one exists, or the backing band, which plays in your key |
| YouTube audio without the video | YouTube API policies III.I.8 and III.I.9 (source 24) | YouTube opens with its video |
| Shared library of current worship songs | Subscriptions cover one church; PraiseCharts terms say music "cannot be shared with other churches" (source 25) | Church-private libraries plus the Songbook |
| Public community | Owner's decision: team only. Rule 1.2 adds moderation duties (source 13) | Team feed |
| App switches on Do Not Disturb by itself | No iOS API (source 15) | Focus filter plus guided Shortcuts setup |
| Android members at launch | The owner ruled out changing the Worship Lineup web app, which was the stopgap | Android later (6.4) |
| Copyrighted songs for bands | Bands have no licence like CCLI (risk 14) | Songs of your own, Paste chords and lyrics, the Songbook |
| Subscriptions | The owner chose to sell Plus once (round 10) | Nothing to buy: the app is free for now |

### 6.6 What must always hold

Each sentence holds in every case and in every order of events, except where a line under it says it is not kept yet or not built yet.
The reasons and details are in the sections above, VISION.md and the technical documents.

**Groups and privacy**

1. A group's songs, dates and feed are shown to nobody outside the group.
   Not kept yet: a person removed from a group can still get a push when a leader moves or removes a past date they had a part on.
2. A song in a group's library stays in that group: it is never copied to a person's own songs, another group or the Songbook.
   When a group's song is removed while somebody has it open in an editor, saving it as a new song puts it back in that group, and is not offered to somebody who can no longer add songs there.
3. A private note, drawing or chord mark is shown to nobody else until its author shares it with the group.
4. A person's progress marks, practice days and practice tempos are never shown to a band, a church or its leader; a ready mark is the only practice signal a team shares.
5. The app never lowers a person's progress mark.
   Not kept yet: a mark picked on a starter song as Just me, or after the person chose to sign out, can be lowered by the first sync after they sign in.
6. A person's own key, capo, lyrics view or practice tempo never changes what the rest of the team sees or hears.
7. Only a group's leaders and church admins plan its dates, publish its setlists and change its events.
8. Analytics are anonymous counts, sent only while signed in, and never carry a name, a group's song, post text or a note.
9. Start over leaves none of the person's songs, choices or marks on the device.
10. Signing out takes every group's songs, dates and feed off the phone, and pushes to that person on that phone stop; after a sign-out without a connection they stop once the server hears it, which it does not if the app is closed first.
11. A phone shows a person only the groups and data read with their own sign-in.
12. The tuner's microphone is open only while its page shows, and never during a call.
13. Chord timing a phone works out stays on that phone until a member saves it to the group's chart.

**Stage**

14. Stage mode works without a connection, and a missing connection never blocks it.
15. The app never shows a notification, pop-up or sound of its own in stage mode.
    The question about a song a teammate changed while the person edited it waits for the end of the set.
16. A reminder from the app never arrives during stage mode or in the 3 hours before any date.
17. When a leader tapped Lead the team, they keep the lead until another leader taps it later, they leave, or their phone sends nothing for four hours. A tap slowed on its way to the server counts as later by the time it was on its way.
    Not kept yet: until the server reads which run of stage mode an exit belongs to ([#1505](https://github.com/rojcarranza/praiselineup/issues/1505)), a leader's own late exit still ends the lead they tapped for since.
18. At most one phone says it leads the team, once both phones heard from the server after the last change.

**Nothing lost**

19. A new song, date or event is made once on the server, however often the phone sends it.
20. The last words a leader saved stay on their phone, or in the question "your version or theirs", until the server has them, the leader lets them go, or the app says the server refused them.
21. A save never replaces a teammate's version of a song that the person who saved was not shown; for setlists, dates and events the last save wins.
22. The team never reads a setlist edit before a leader publishes it, except that a key or tempo change for one song, or a change to the sets, on a published setlist reaches the team at once, and an edit made while it says Publishing goes to the team with that publish.
23. A phone with nothing left to send that has read the server since its last change shows what the server holds.
24. Leaving a group keeps every song of your own.

**Adding songs**

25. Nothing a person brings to Add song is saved before they tap Save.
26. A file the app could not read fully is never saved with chords missing.

**Licensing**

27. The app ships no restrictively copyrighted song.
28. A song keeps its title, writers, copyright line and CCLI song number.
29. A licensed catalog song is shown only to church groups and only while its licence runs, except on dates that already play it.
30. Nobody in a group can change, delete or copy a licensed catalog song.

**Money**

31. A church is never charged, and joining any group is free.

---

## 7. Screens and flows (for design)

This section lists every screen so the design team can draw PraiseLineup.
Start with [DESIGN-BRIEF.md](DESIGN-BRIEF.md), which says what to deliver, and tap through the wireframe at [redesign/wireframe.html](redesign/wireframe.html).
The rest of the PRD gives the reasons.

Screen numbers are stable, because the app's code and tests refer to them.
New screens take new numbers (24 to 34); removed screens keep their gap.
Each screen is marked **New**, **Changed** or **As today**, against the app of round 7.
Plus is built and switched off, so screen 34, flow 16 and free song counts apply only if it is ever switched on.

### 7.1 Design principles

- **The design team's look** (delivered 28 October 2026, `design-system/`): Figtree for text and Newsreader for large titles, both bundled under the SIL Open Font License; SF Symbols; standard iOS controls tinted from the design tokens; light and dark mode, with a choice in Settings (assumption 10).
  The design system stays, with three light themes: Volt by day (the default), Fresh evergreen and Sunrise.
  The app shows the PraiseLineup lockup (logo and reversed logo; PLS-214); its app icon follows the light theme (PLS-455).
- **Where the design differs from this PRD, the design wins** (owner's decision, PRE-9): four tabs (now named Home, Library, Tools and Groups, 7.2) with Settings behind the avatar; This Sunday and the setlist on one screen; a five-button song dock (Key, Capo, Click, Lyrics, Display); stage mode exits by press-and-hold, with taps on the right 70% going forward and the left 30% back; no stage click except the drummer's locked tempo panel; My part as seven tiles over three screens (Chords, Drums, Vocals); Combine songs instead of Move from Worship Lineup.
  PraiseLineup keeps these; the first and fourth tabs are now named Home and Groups for everyone (7.2).
- **Three audiences, one app.**
  The words follow the group (7.7).
  Faith words appear only inside a church group; a Just me player or a band never reads them.
- **The whole song at a glance.**
  Song screens fit the whole song on one screen where possible, in two columns by default, and up to three in stage mode on a wide screen, because hands are busy on instruments.
- **Stage first.**
  Stage mode follows the app's light or dark, with large type readable on a music stand.
  Chords stand out from lyrics by colour and weight and sit above the syllable they belong to.
- **Same screens, two roles.**
  Leaders see the controls that change things for the group; members see the same screen, and their changes to a chart are their own.
  No separate leader app.
- **Offline is normal.**
  The first tab says when it shows saved data, stage mode says Offline ready, and nothing blocks.
- **Big, calm controls.**
  Apple's minimum control size on iPhone and iPad is 28 by 28 points, with about 12 points of padding around bezelled controls; stage controls go well beyond that (source 33).
- **Text grows.**
  Support Dynamic Type; Apple suggests text that can enlarge to at least 200% (source 33).
  VoiceOver labels on every control.
- **Warm, plain words.**
  Ready marks are a check mark, not a score.
  No streaks or leaderboards.
  A song's progress mark (Learning, Can play, By heart) is the person's own and private, and the practice tempo against the song's tempo is the only number beside it (PLS-975).
- **iPhone and iPad.** iPhone uses a tab bar. iPad uses a sidebar and detail view and works in landscape on a music stand.

### 7.2 Navigation

Four tabs on iPhone.
The four tabs have the same names for everyone: **Home**, **Library**, **Tools** and **Groups** (owner's answer after round 10, section 14).
Home's icon is a house.
What Home and Groups open follows who is using the app:

| Who is using it | Home opens | Groups opens |
|---|---|---|
| Just me | Practice | Groups, with Play with others |
| One band | Next gig | The band's page, under its name |
| One church | This Sunday | The team's page, under its name |
| Two or more groups | Home: every group's dates, soonest first | Groups: a list of them |

| Tab | Holds |
|---|---|
| **Home** | Practice (Just me), Next gig (band), This Sunday (church) or every group's dates (two or more groups); date page, earlier dates, church events, setlist, setlist editor, new date, stage mode |
| **Library** | Every song the person can see, song chart, song editor, Add song (pick from the Songbook, paste, type, import, combine) |
| **Tools** | Tuner, metronome |
| **Groups** | Groups list; each group's Feed, Schedule and Members; invite; leave |
| **Settings** (behind the avatar) | Account and profile, My part, appearance, language, the Songbook, notifications, calendar, Stage Focus setup, Spotify and Apple Music, every library's icon and color, a group's name, removing someone and handing over, contact and privacy, owner admin |

- Home shows only what is next for the person, and repeats no action of another tab, so it does not grow into a page of everything.
  One card from before this rule still does: Play with others on Practice offers the two buttons that Groups has for a Just me player.
- A tab's name never changes; the title of the page under it can.
  When a Just me player starts or joins their first group, Home shows that group's next date and Groups opens that group.
  At a second group Home lists every group's dates and Groups lists the groups.
  Leaving a group reverses it.
- **iPad:** the sidebar lists Home, Library, Tools and Groups, with each group by name under Groups when there are two or more, and Settings.
  The iPhone wireframes stand for iPad too (assumption 21).
- **First run** comes before the tabs: Welcome, How will you play?, then Just me to What do you play? (which can be skipped) and Practice, or start a band, create a church, or join with a code.
  The sign-in sheet (Apple or Google) appears on a step that starts or joins a group, for a returning person, and in Settings.

### 7.3 Screens

Each screen lists its purpose, what it shows, its actions, and the states to design.
The wireframe draws the screens marked with a dagger (†).

**First run**

1. **Welcome** (Changed) †. The name PraiseLineup, the promise "Your songs, in your key, ready to play." and the line "Charts, a click and a stage view that works without Wi-Fi.
   For you, your band or your church team."
   Actions: Get started; I have an invite code; I already have an account (the sign-in sheet, Apple or Google, for a returning person on a new phone).
   No other sign-in here.
   State: no network (Just me still starts).
2. **How will you play?**
   (Changed; was Create or join) †. Four choices: **Just me** ("Your own songs, practice and stage mode.
   No account needed."); **With my band** ("Shared songs, setlists, gigs and rehearsals."); **With my church team** ("Sunday setlists, the rota and the team feed."); **Join with a code or link**.
   A line under the title: "You can add a band or a church team later."
3. **Create a church** (Changed) †. Church name, country, CCLI licence number (optional), first team name, "I am 16 or older".
   Action: Sign in and create (the sign-in sheet, Apple or Google), moved here from Welcome.
   Next: invite.
4. **Join a group** (Changed; was Join a church) †. A code field, or opened from a link; the group's name and kind ("The Wanderers · Band", or for a church its name and team); "I am 16 or older".
   Showing who invited you is not built yet.
   Action: Sign in and join (the sign-in sheet, Apple or Google), or Join for a person already signed in.
   Joining is free.
   States: invite expired; already a member; joining a second group (from an invite link, or from the + on the page of a person's one group).
5. **Invite** (Changed) †. The title follows the group ("Invite your band", "Invite your team").
   A 6-character code valid for a week and a Share invite link button.
24. **Start your band** (New) †. Band name, your part, "I am 16 or older", and "Your bandmates join free."
    Action: Sign in and start (the sign-in sheet, Apple or Google).
    No country and no CCLI licence.
    Next: invite.

**First tab** (named Home, 7.2)

6. **This Sunday** (Changed) †. As today: next service date and time, team, my role; the setlist's songs with key and tempo, headed "Setlist · 5 songs"; ready progress, mine and the team's; an announcement banner; a large "Start stage mode" button.
   States: no setlist yet (leader sees "Build setlist"); offline.
   A Getting started card sits under the date line for a person who started or joined this group after PLS-442 shipped: five steps for a leader, four for a member, each ticking itself (PLS-442).
   Where things are opens a sheet in the group's words, Hide removes the card for this group, and a Settings row brings it back (a person already in the group sees no card until they turn it on there); it leaves by itself once every step is done, and a finished card stays gone for good, even when a step is undone later (a setlist edited back to draft, an emptied setlist, the next date's cleared ready marks).
   Leader: Invite your team, Add your songs, Choose who plays, Build this Sunday's setlist, Publish it to the team.
   Member: See when you play, Open a song in the setlist, Mark it ready, Play it in stage mode; with no setlist yet its steps 2 to 4 read "When the setlist is published".
   A Today's practice card (E), Make Apple Music playlist, New releases from your artists and the leader's script note are here too.
7. **Setlist** (Changed; was Lineup, shown inside This Sunday since PRE-9).
   Songs in order, each with key, tempo, time signature and reference links; the leader's script note; my part and who is ready.
   Who plays what is on the date page.
   For a band the songs sit in sets.
   Member actions: open song, practise, mark ready, make the date's Apple Music playlist.
   Leader actions: edit, publish.
8. **Setlist editor** (Changed; leader).
   Add songs from the library, narrowed by song tag (a song of the leader's own goes in as the group's copy, as Add to a group makes, and stays theirs; picked again, it plays that same copy), reorder by dragging, set key, tempo and time signature, notes, singers' keys, script note and links; each song shows its sections, and the order they are played in is set on the song's page.
   For a band: add sets, name them, give each a length and move songs between them.
   Publish notifies the people on that date.
   States: draft, publishing (in a group on the server, until the server has taken the publish), published and edited; an edit to a published setlist in a group on the server leaves it edited until the leader publishes again (the leader sees an Edited badge, and the team still sees the earlier setlist; publishing the edit sends no new notice, and Publish changes takes the leader back to the page they opened the editor from, while the first publish keeps the editor open with its Published note), and with no server it returns to draft, while a key or tempo change for one song keeps it published.
   Taking out the last song is such an edit too: the leader's editor, This Sunday and the date's page say the team still sees the earlier setlist, and Publish changes leaves the team with no songs for that date, which the editor says before the tap.
   Each song, in the editor and in Add from library, shows "Last used" with the date it was last in an earlier setlist of the group (services and gigs, passed or coming, published or draft; not rehearsals or removed dates), in amber when that was one of the 2 dates just before the one being planned and grey otherwise; a song with no earlier use shows none.
   VoiceOver reads it with the row.
   Members see no change, and the server's dates carry `firstPublishedAt` so every leader's phone reads the same state.
9. **Stage mode** (Changed) †. As today: full screen, in the app's light or dark unless the person chose dark or light for it; the chart in the set key with the member's own capo, fitted to one screen in two columns by default, or the song's own 1 or 2, where possible; now and next song (tap the next label to open that song from its first page); page indicator; tap zones and pedal page turns; hold to exit.
   New: for a gig it runs through every set in order, showing the set and song ("Set 1 · Song 1 of 5") and, between sets, the next set's name.
   The Focus filter is the Stage Focus.
   New: a Pad button in the top bar plays a soft pad made on the device in the song's key, off until tapped; it follows each song's key and fades across on a song change.
   The order the song is played in (PLS-750) shows under its title, read only, unless the Song order switch in the Display sheet is off.
   States: offline (normal); last page of the last song of the last set.
25. **Practice** (New; the Just me home) †. "Your songs"; Keep practising, songs with their key and ready mark; Setlists, the one setlist, such as "Open mic, Friday" with "5 songs · about 20 minutes", Start stage mode and Edit setlist; a Getting started card at the top while steps are left (Choose your first songs, Open a song, Build a setlist, Play it in stage mode; Where things are, which opens a sheet, and Hide, with a Settings row that brings it back).
    States: no songs yet (a hidden Getting started card leaves one No songs yet card with Pick from the Songbook and Add your own, and the setlist sheet offers Pick from the Songbook beside Go to Library); Keep practising lists up to five: the person's own songs, then their Songbook picks in the order picked, then other songs.
    A Today's practice card (E) sits under the Getting started card.
26. **Next gig** (New; the band home) †. Title "Next gig"; date, time and place; the leader's pinned announcement ("From Sam: Load-in at 19:00 at De Kroeg, Utrecht.
    Two sets of 45 minutes."); my practice progress and the band's ready marks; Start stage mode; the setlist by set ("Set 1 · 5 songs", "Set 2 · 4 songs").
    States: nothing planned (leader sees "Plan a gig", which opens the Schedule); a rehearsal with no sets; offline.
    A Getting started card sits under the date line, or under the Nothing planned card when nothing is planned, for a person who started or joined this group after PLS-442 shipped: five steps for a leader, four for a member, each ticking itself (PLS-442).
    Where things are opens a sheet in the group's words, Hide removes the card for this group, and a Settings row brings it back (a person already in the group sees no card until they turn it on there); it leaves by itself once every step is done, and a finished card stays gone for good, even when a step is undone later (a setlist edited back to draft, an emptied setlist, the next date's cleared ready marks).
    A band leader's steps are Invite your band, Add your songs, Plan a gig, Build its setlist and Publish it to the band; a member's four are the same as a church member's.
    A Today's practice card (E) sits under the date's card.
27. **Home** (New; two or more groups; titled Lineup until 0.7.0) †. "This week": the next date in any group as a large card with its kind ("Friday 6 November · 20:30 · Gig"), my practice progress and Start stage mode.
    "Coming up": every group's dates soonest first, each row with weekday and day, title, group and place or my part, and a tag with the group's short name in its colour.
    Below, Earlier: the last two dates of each group, and All earlier dates; church events show in Coming up.
    Tap a row: the date page.
    States: nothing planned in any group; a date with no setlist yet; offline.
    With two or more groups the Getting started card shows only for the open group, titled "Getting started in <group name>" (PLS-442).
    A Today's practice card (E) sits under the date's card.
28. **Date page** (New).
    One date of any group: its kind (service, gig or rehearsal), date and time, place for a band, who plays which part, the setlist by set (a setlist with no named sets sits under one Setlist label that gives its song count and length, as This Sunday's does; a tap on a song opens its chart as that date plays it, in the date's key, tempo and time with its note for the band; on iPad the page opens over the Schedule in its column and the chart in the column beside it, as This Sunday's songs do), notes, Start stage mode.
    A church service shows the same parts as a gig, without a place unless it has one.
    Leader actions: edit the date, edit the setlist.
    A date before today opens the same page read-only: a Passed badge, the setlist with each song's key and tempo, who played what and the notes, with a full-width tinted **Practise in stage mode** button at the top (PLS-886; greyed out when the date has no songs) and no Edit, Edit setlist, Assign or Roles (and no playlist button); its setlist editor stays locked.
    A leader (or church admin) sees a red Remove this service (gig, rehearsal) button under the notes on every date, coming or passed.
    It asks once ("Its setlist and who plays are deleted for good. This can't be undone."), deletes the date for everyone in the group and closes the page; members never see it.
    Practise in stage mode opens stage mode on that date's songs, in the date's own key, tempo, time and note, on this phone alone: no following the leader and no shared page turns, the top bar says Practice where it says Offline ready, and it works offline.
    This is how a leader cleans up a mistaken passed date.
    A page held open on a date that was removed says so ("This date was removed.").
29. **New date** (New; band leader).
    Kind (gig or rehearsal), date, start time, place, sets (how many, and each one's length), and who plays which part, from the band's own parts list.
    The same form edits a date.
    Next: the setlist editor.

**Library**

10. **Library** (Changed) †. Opens on the person's libraries (PLS-765, on for everyone since 0.6.0): each group, Mine, Catalog while a church group has licensed songs, and the Songbook, with one search across them and a Recently opened shelf of the last ten charts, kept on the device only; a person in one group, or playing alone, opens straight on that group or on Mine.
    A library lists its own songs A to Z or Recently added, with a letter index, its own search and its tag buttons, and on iPad the libraries sit on Library's home as on iPhone, with the sidebar listing only sections and groups.
    Each library lists its own songs.
    A row of tag buttons under its search leaves only the songs with every picked tag (PLS-330), and each row shows title, writer, time signature, tempo and key; in a search across libraries a tag names whose song each result is (the library's name, or the group's name in its colour, PLS-632).
    A group's library holds only the group's songs, never the person's own (PLS-493).
    Mine is the person's own songs; they rename it, 1 to 20 characters of letters, numbers, spaces and ' ’ - . , & ( ), by holding its row on the home or in Settings > Library > Your library; the name stays on this device and may not match Songbook, a group's name or, with one group, its Church or Band name, and a name saved earlier that one of those has since taken shows as Mine until it is free again.
    Every library wears an icon and a color the person can change (issue #1270): each group, Mine, Catalog and the Songbook, one of nine colors or any color of their own, which the app darkens or lightens where the icon or the name on its tag would be hard to read.
    Holding a library on this page (or its VoiceOver action) opens Icon and color, and Settings > Library > Icons and colors lists them all; the sheet says which other library already wears the picked color, and for Mine, Catalog and the Songbook it offers the original look back.
    Only the person sees their looks, kept with their account on every device they sign in to; for Mine, Catalog and the Songbook a pick shows at once, and one made with no connection or signed out waits on the device until it can be sent; a group's pick needs a connection, and without one the sheet stays open and says why above Save; Start over and Delete my account clear them.
    The look shows wherever the library does: Library, the song lists and their source buttons, Add song, Settings and the share panel, never in stage mode.
    While the Songbook switch is off (PLS-923) the Songbook library holds every Songbook song to browse and the person's picks go into their lists; it has Pick from the Songbook, and a Songbook song's page has Add to my songs, which then reads In my songs.
    **Add song** (+) opens a sheet that with two or more groups first asks **Add to** (Mine or one of your groups; with one group nothing is asked, and the plus on the libraries page adds to the group when the person leads it, the plus inside Mine to Mine), then offers Pick from the Songbook (a list of the Songbook with a search and a tick per row, whose button reads Add N songs; for a group, each ticked song becomes the group's own copy and a song the group already holds reads In the library) and two menus. **Import a chord sheet** opens Files (chord sheets of any kind, read by what is inside them; reviewed before saving), Photos and Scan with the camera (a picture of a chord sheet, or paper pages scanned as one song, read on the phone and checked against the picture before saving) and Paste (the system Paste button, so no Allow Paste prompt: copied text opens a new editor with the text already read, a copied picture or PDF starts an import). **Create a song** opens Write it (one editor for chords above the words and chords in square brackets; when the chart box holds only a web address, typed or pasted, **Read this page** reads that chord page on the phone, as the share panel does, and fills the title and chart with what it finds; with no connection or no chords on the page it says so and keeps the address) and Combine songs.
    On a song of your own: Add to a group, which gives the group its own copy.
    State: an empty library says "No songs here yet.".
11. **Song chart** (As today, two word changes).
    Chords over lyrics, each chord in colour above its syllable.
    Dock: **Key** (12 keys, original marked, semitone up and down), **Capo** (0 to 11), **Click**, **Lyrics**, **Display**.
    Display: text size (A− and A+), Columns (Auto, 1, 2), Fit to screen, Lyrics only, Chord diagrams, Song order, Nashville numbers, Show notes.
    Top bar: add to a group, share, draw, listen, edit chart, and more (archive, delete).
    What a narrow bar has no room for stands by name in one menu at its right; draw, listen and edit chart stay in the bar.
    **Metronome bar** at the bottom while the click plays: start and stop, tempo with up, down and Tap, beat lights with beat 1 accented, the song's count-in, Auto-scroll and Sound.
    It floats over the chart and hides 3 seconds after the count-in or the last touch, leaving the tempo and the beat on the Click button, which brings it back (PLS-31).
    **Tap a chord:** a sheet with its guitar, ukulele or piano diagram, picked at its top and remembered on the device: finger numbers, open and muted strings, and other fingerings by swipe, or the keys to press with their notes named.
    **Fit** (on by default), **Columns** (Auto, 1, 2), **A− and A+**, and a **Show notes** switch.
    Tap a line to add a note.
    Credits at the bottom: writers, copyright, CCLI song number.
    The church's CCLI licence number on church songs is not built yet.
    Anyone edits their own copy of the chart; a leader can edit it for everyone and see Versions.
    The page also has Song order, drawing, loop a section with the tempo ladder, listen with a recording strip, song progress and Mark ready.
    States: capo on ("Capo 2: play G shapes, sounds in A"); "Not the team key" badge, which reads "Not the band's key" in a band; lyrics only; chord sheet open; metronome playing with auto-scroll; personal practice tempo ("Practising at 60, team tempo 72"); two columns fitted on iPad and iPhone; one column where a word would break or one column needs fewer pages; too long to fit (pages); notes shown and hidden; light and dark; a group's copy of your song.
12. **Song editor** (As today; leader, or anyone for their own songs).
    ChordPro text with a live preview; tags, with a field to add one and the library's other tags one tap away (PLS-330); required credit fields (an edit never clears a credit the song has, and never asks for one a song came without, such as an imported sheet's missing copyright line); the original key, which can be looked up or found from a recording; singers' keys; a Key menu with the 12 major and the 12 minor keys, the song's own mode first, so a song can be set to a key such as Em without a ChordPro key line; it corrects the name of the key and moves no chord, here or on a planned date; section markers; revision history with restore.
    Editing a group's copy never changes your own song.
    State: conflict ("your version or theirs").
30. **Paste chords and lyrics** (New; since PLS-1190 the song editor itself, opened by Write it or by Paste).
    A large text field for chords-above-words text or ChordPro in brackets, with a line saying what the app read (for example "7 chords read, written above the words"), beats per chord only when the text holds only bracket chords, a live chart preview beside or under it, the fields title, writer, key, tempo and time signature, and a list of lines the app could not read.
    Action: Save, to Mine or the group chosen in Add song.
    States: nothing pasted yet; some lines not understood; no title yet.
31. **Combine songs** (As today; inside Add song).
    Sections from two songs, in one key, with the credits of both.
    A song added to a group takes that group's songs, the person's own and the Songbook's.
    The same song can stand in both slots: its sections then show for each slot, and the new song names it and its credits once.
    A song added to Mine takes only the person's own and the Songbook's, and for someone in a group the song sheet says that a group's songs stay in that group.
    A catalog song is never offered (section 8, rules 1 and 6).

13 and 14 are removed: the Practice list and Practice song were folded into This Sunday and the song chart (PRE-9).
Their numbers stay unused.

**Tools**

15. Removed (PLS-890: the own-audio player).
    The number stays unused.
16. **Tuner** (PLS-844 piece 3).
    Note name, whole cents beside it in a fixed place that change at most six times a second, a meter, a trail of the last four seconds, the word to Tighten or Loosen the peg, and the strings on a headstock as a guide.
    A string that holds in tune for half a second is done: a ring closes over the half second, a large tick shows for a second and the string keeps a tick on the headstock.
    Then the page names the next string without a tick and its button pulses, until every string is done, when the page says so and offers Strum all strings.
    After a picked string the tuner goes on to the next one by itself: it listens for all strings and holds to the next one once that is heard, not while the finished one still rings.
    In Auto the strings can be tuned in any order.
    A tick goes only when that string later reads more than 6 cents off for half a second.
    Each string that is done sounds a short bell on its own note and taps the phone; the last string gets a longer bell and a stronger tap.
    The sound plays in Silent Mode too, and a string that is done sounds again only after it was out of tune.
    The speaker button beside Auto turns the sound off, never the tap, and the device remembers it.
    VoiceOver says "Low E in tune, next, the A string", and with Reduce Motion each step is a still page.
    The row at the top of the card names what is tuned (an instrument and its tuning, with A4) and opens a sheet: a headstock choice for a guitar (acoustic 3+3, electric 6-in-line), one row per instrument with its strings as chips (acoustic and electric guitar, bass with 4 or 5 strings, ukulele, Chromatic, which names any note and has no headstock), then that instrument's fixed tunings (guitar: Standard, Drop D, Half step down, Whole step down, DADGAD, Open D, Open G; bass 4: Standard, Drop D, Half step down; bass 5: Standard; ukulele: Standard with the high G, Low G).
    The sheet also holds the reference pitch (A4 from 430 to 450 Hz, tap the value to reset to 440) and Hear the note (a speaker on each string; listening pauses while it plays).
    The pill at the top right reads Auto, or the picked string's name; its menu goes back to Auto and offers Strum all strings: strum every string once and each row shows how far that string is, in whole cents, or Not heard; tapping a string starts tuning from it.
    The tuner starts on what My part plays (Guitar, Bass or Ukulele) and keeps the person's own choice on the device.
    When a string goes quiet the last reading stays, dimmed and labelled "Last reading", until the next pluck, a tapped string, leaving the page, or ten seconds with no new reading.
    All of it is free.
17. **Metronome** (As today). Tools is one page with two segments, Metronome first and Tuner.
    Tempo with tap tempo, time signature and sound; a song's own count-in; this setlist's saved tempos.
    It opens on Free (72 BPM, 4/4) when the next date has no songs on the phone, when there is no date, and for a Just me player; a side the person picks, or starts the click on, stays while the app runs (PLS-888).
    The switch reads Lineup | Free.
    A date row under it shows the date that plays (the next date until another is picked) with a Change button for a person in a group; Change opens Choose a lineup: each group's next date, then every earlier date of every group, newest first under month headings, in Home's rows, a date with no songs on the phone greyed (except the open group's next date, which stays pickable as the way back from an earlier date).
    A date of another group opens that group.
    An earlier date plays its own songs, tempos, times and count-ins, with the person's practice tempo on top, offers no Save for team and sends nothing to the team; it works offline (PLS-888 piece 2).
    A Just me player has no dates and never sees the sample church's: the Lineup side plays their setlist, as Start stage mode does, under a row with no Change that names it and its size ("Open mic, Friday", "5 songs · about 20 minutes"), and Save for team writes where their chart from the Library does; with no songs in the setlist it reads "No songs in your setlist yet.
    Free plays any tempo."
    (issue #948).

**Groups** (the fourth tab, 7.2)

32. **Groups** (New) †. Each group I am in, with its kind, size and my part ("The Wanderers · Band · 4 people · drums"; "Riverside Church · Church · 5 people · drums").
    Holding a row opens Icon and color.
    A card, Play with others: "Start a group, or join one with a code.
    Joining is always free.", with Start a group (a sheet that asks With my band or With my church team) and Join with a code; the same card on Practice, Groups and Groups for Just me.
    For Just me, only that card.
    With one group, the tab opens that group directly, and a + in its title bar, on Feed, Schedule and Members, opens a menu with Start a group (the same sheet) and Join with a code.
18. **Feed** (Changed) †. A group's page has three parts: Feed, Schedule and Members, a band under its name and "Band · 4 people", a church under its team's name and the church's.
    A member can Request a song.
    Church feed as today: announcements pinned on top, then posts (a devotion, a prayer request or anything else), with no expiry and no reaction.
    Band feed: announcements, notes and song requests ("Note: New intro for Rising Sun: four bars of guitar alone, then all in.").
    A menu to report or block.
    State: empty feed.
19. **New post** (Changed).
    The kinds follow the group: post (anyone) and announcement (leaders) in a church; announcement and note in a band.
    Text only.
20. **Schedule** (Changed; was Rota) †. The group's dates by month, with the kind of a gig or rehearsal, the place and sets for a band, my part and the setlist's state; church events; my dates highlighted.
    Members mark away dates and say when they can't make a date.
    Leader actions: plan a gig (screen 29) or add a service, add a church event, assign people from the group's own parts list.
    A person in one group, whose Home shows only that group's next date, finds the same Earlier list at the end of the Schedule.
21. **Members** (Changed) †. Members with their role; people not on the app yet, with Add a person; invite; edit the group's parts list, called Roles (leader); a church's calendar link; the review queue of reported posts (leader); at the bottom, **Leave** followed by the group's name.
    Showing each member's parts and changing a member's role are not built yet.
33. **Leave a group** (New sheet) †. "Leave The Wanderers?" and what happens: your own songs stay yours; songs you added stay with the group, as its copies; its songs, dates and feed leave this phone (this iPad on an iPad); a group's only admin hands over first, unless nobody else is left.
    Actions: Leave; Close.
    Under them: "Join again any time with a new code."
    States: only leader with other people in the group (Leave becomes Hand over first); the last person (Leave becomes Delete and leave, and the server deletes the group with its songs, dates and feed).

**Settings** (behind the avatar)

22. **Settings** (Changed).
    Account: for Just me, "Not signed in" with a sign-in (Apple or Google) to join or sync; signed in, Sign out says "Signed in with Apple" or "Signed in with Google"; Profile (name and photo); Sign-ins section to link the other sign-in so both open the same account and library (PLS-265); My part; language; the Songbook switch and Your library; notifications by kind and the daily practice reminder; "Add my services to Calendar"; Stage Focus setup; Spotify and Apple Music; appearance (light or dark) and the smallest text size; a group's icon and color, name and removing someone; Start over for Just me without an account; contact and privacy.
    For a group, the same row while that group's Getting started card is hidden or was never turned on, with steps left (PLS-442).
23. **Owner admin** (Changed; owner only).
    Announcements, maintenance message, minimum app version, feature switches, blocked groups, usage counts (groups, active this week, people, published dates, blocked groups), the licensed catalog.
34. **Plus** (New sheet, built and switched off) †. "PraiseLineup Plus": Unlimited songs of your own; Sync and backup on iPhone and iPad; Group songs never count toward the 30.
    The price, "$14.99 once", with "Yours to keep, no renewals".
    Buy Plus opens Apple's purchase sheet; Restore purchase; "Churches stay free.
    Anyone joins any group free."
    States: buying; bought; restore found nothing; no network.

### 7.4 Key flows

1. **A leader's first Sunday:** Welcome, Get started, With my church team, create a church and sign in, invite the team, add or import songs, build the setlist, publish.
2. **A member joins:** tap the invite link, see the group, confirm age, sign in, land on This Sunday (or on every group's dates when already in another group).
3. **Practice:** a "setlist published" notification opens This Sunday; the member practises a song with the click, then marks it ready; the leader sees the progress on This Sunday.
4. **Sunday:** This Sunday, Start stage mode, the pedal turns pages, the next song follows, a deliberate exit.
5. **Prayer:** Groups, New post, a prayer request as a post; teammates get "New post in Sunday band" and read it in the feed.
6. **Add a song:** Library, Add song, Create a song, Write it, type or paste the chart, fill the credits, save; the song appears in search and can join a setlist.
7. **Play it your way:** open a song, Key, choose A; Capo 2 to play G shapes; tap C to see its fingering; the vocalist turns on Lyrics only.
8. **Practise with the beat:** a guitarist opens Amazing Grace, taps Click, slows it from 72 to 60 to learn the changes, hears one bar of count-in, and plays along while the beat lights flash and the chart scrolls by itself.
9. **The whole song on the music stand:** on an iPad held sideways, It Is Well with My Soul opens fitted in two columns; the player taps A+ once, adds the note "softly here" to verse 3, and hides notes before the service.
10. **Just me starts** (new): Welcome, Get started, Just me, What do you play?; Practice opens with no songs under Keep practising and the player picks two from the Songbook through Getting started's first step; the player adds Scarborough Fair with Write it, makes the setlist "Open mic, Friday" and starts stage mode.
    No sign-in at any step.
11. **A band starts** (new): Get started, With my band, Start your band ("The Wanderers", drums), sign in; Invite your band shows the code K7Q-4MD; Lotte joins with the code and lands on Next gig.
12. **Join a second group** (new): Ruth, already in Riverside Church, opens Groups, taps the + in the title bar, then Join with a code, enters K7Q-4MD, sees "The Wanderers · Band" and joins; The Wanderers' invite link leads to the same page.
    The tabs keep their names; Home, titled This Sunday until now, is titled Home and shows Friday's gig above Sunday's service, and Groups lists both groups.
13. **Leave a group** (new): Groups, The Wanderers, Members, Leave The Wanderers, Leave.
    Home shows This Sunday again and Groups opens Riverside Church's page; Ruth's own songs stay.
14. **Plan a gig** (new): Sam opens Next gig, taps Plan a gig, then Plan a gig on the Schedule, picks Gig, Friday 6 November at 20:30, De Kroeg in Utrecht, two sets of 45 minutes; assigns parts; builds Set 1 and Set 2; publishes, and the band gets a notification.
15. **Gig night across sets** (new): Next gig, Start stage mode; the pedal turns pages through Set 1; after its last song the screen names Set 2, and stage mode carries on into it; hold to exit.
16. **Buy Plus, then restore** (only if Plus is switched on): a Just me player with 30 songs adds a 31st; the Plus sheet opens; Buy Plus, sign in, Apple's purchase sheet; the song saves.
    On a new iPad: Settings, Restore purchase, and the songs sync.
17. **Your song into the band** (new): Ruth opens Wayfaring Stranger in Mine, taps Add to a group, picks The Wanderers; the band gets its own copy; Sam moves the band's copy to Dm, and Ruth's copy stays in Em.

### 7.5 Sample content for mockups

Use public-domain songs and invented people, never real copyrighted songs.

- Church: "Riverside Church"; team: "Sunday band".
- Church people: Anna Visser (leader, acoustic guitar), Daniel Bakker (keys), Ruth Jansen (drums), Mark de Boer (bass), Esther de Vries (vocals).
- Band: "The Wanderers", invented.
  Sam Mulder (leader, guitar), Lotte Smit (vocals), Bram (bass), Ruth Jansen (drums).
  Ruth plays in both groups.
- Dates: service Sunday 8 November, 10:00; gig Friday 6 November, 20:30, at De Kroeg in Utrecht, two sets of 45 minutes; rehearsal Tuesday 10 November at Studio 3; wedding gig Saturday 21 November in Amersfoort, one set.
- Just me: the setlist "Open mic, Friday", 5 songs, about 20 minutes.
- Invite code: K7Q-4MD, valid for a week.
- Announcements: Anna, "Run-through at 9:15.
  Ruth, the click is on in-ears this week."
  Sam, "Load-in at 19:00 at De Kroeg, Utrecht.
  Two sets of 45 minutes."
- Setlist for Sunday: Holy, Holy, Holy (D, 4/4, 92 BPM); Come Thou Fount (D, 3/4, 90 BPM); Be Thou My Vision (D, 3/4, 84 BPM); It Is Well with My Soul (C, 4/4, 76 BPM); Amazing Grace (G, 3/4, 72 BPM).
  Keys and tempos are examples.
- Traditional songs for the band and Just me: Wayfaring Stranger (Em, 4/4, 72 BPM); Scarborough Fair (Am, 3/4, 96 BPM); Down to the River to Pray (D, 4/4, 80 BPM); House of the Rising Sun (Am, 6/8, 76 BPM); When the Saints Go Marching In (F, 4/4, 160 BPM).
  They are drawing examples.
  Wayfaring Stranger, Scarborough Fair and Down to the River to Pray passed the copyright check of their words (section 8); House of the Rising Sun and When the Saints Go Marching In did not.
  These songs are sample content only: the Songbook does not offer them.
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

- Same line, key changed to A: A[A]mazing [A7]grace, how [D]sweet the [A]sound.
  With capo 2 it shows the G shapes again, with "Capo 2: play G shapes, sounds in A".
- Chord diagram for the sheet: C major, open position, strings low to high x 3 2 0 1 0 (low E muted; A string fret 3, finger 3; D string fret 2, finger 2; G open; B string fret 1, finger 1; high E open).

### 7.6 Wireframes

- **The PraiseLineup wireframe** (current): [redesign/wireframe.html](redesign/wireframe.html).
  It draws direction B, which the owner approved on 2 November 2026 (round 10), in the design system's colours and type: the screens marked † in 7.3.
  Switch who is using it (Just me, a band, a church, band and church), tap through the phone, or jump to a screen.
  It opens in any browser from a clone, uses the app's own font files and needs no network.
  Pictures of every screen it draws are in [DESIGN-BRIEF.md](DESIGN-BRIEF.md).
- **The earlier grayscale prototype**: `prototype/index.html`, defined by [PROTOTYPE.md](PROTOTYPE.md).
  It shows the round 7 app, with the name it had then, and five tabs including Practice.
  It is kept for its song chart, stage mode and Tools states, which have not changed; where it differs from this section, this section wins.

### 7.7 Words

The words follow the group's kind (owner's answers, rounds 8 to 10):

| | Church team | Band | Just me |
|---|---|---|---|
| Home's title | This Sunday | Next gig | Practice |
| Home's title, two or more groups | Home | Home | Home |
| Songs for a date | Setlist | Setlist, in one or more sets | Setlist |
| A date | Service | Gig or rehearsal, with a place | None |
| Groups opens | The group's page | The group's page | Groups, with Play with others |
| Feed | Announcements and posts | Announcements, notes and song requests | None |
| Add song | Songbook, files, photos, scan, paste, write, combine | The same | The same |
| Key badge | Not the team key | Not the band's key | None |

Renamed everywhere:

| Before | After | Why |
|---|---|---|
| The app's round 7 name | The app's round 8 name | Round 8 |
| Next up (proposed tab name) | Lineup | Round 10 |
| Practice, Gigs, Sunday or Lineup (first tab) | Home | One name for everyone (section 14) |
| Groups, Band or Team (fourth tab) | Groups | One name for everyone (section 14) |
| Lineup (a service's songs), lineup editor | Setlist, setlist editor | Round 10: "Lineup" is the tab, so one word never means two things |
| Rota (screen title) | Schedule | Bands have no rota (Inference) |
| Worship Focus | Stage Focus | One name for everyone (round 10) |
| Create or join | How will you play? | Three ways to start |

The app says Setlist for a date's songs.
The metronome's Lineup | Free switch and its Choose a lineup sheet still use the old word.

---

## 8. Song library and licensing rules

The library has three layers, so no member ever pays per song (Inference, built on sources 14 and 25 to 28).

| Layer | Holds | Who sees it | Who pays | When |
|---|---|---|---|---|
| 1. Songbook (the starter library) | Public-domain hymns with the owner's own chords; traditional folk songs whose words passed a copyright check (I); modern songs under an open licence (CC BY 3.0 or 4.0) or put in the public domain by their writers (PLS-724); the owner's church's own songs; songs whose writers gave written permission | Every user | Nobody | v1 |
| 2. Group library | Songs a church imports from its own SongSelect or PraiseCharts, or a group enters under its own licence or responsibility | That group only | The group, once, to its song provider | v1 for churches; bands with piece 3 |
| Your own songs | Songs a person adds for themselves | That person only | Nobody | Piece 1 |
| 3. Licensed catalog | Songs licensed from PraiseCharts or publishers | Every church, while the `licensed-catalog` switch is on for it; never a band | The owner | Built behind a switch that is off; waits on a licence deal |

Rules the app enforces:

1. A song in a group's library can never be copied to the starter library or to another group.
   The app copies only a person's own song into a group they lead, and a Songbook song into a group or a person's list (L).
   A part of a song counts as the song: Combine songs puts a group's sections only into a song of that same group.
2. Every song keeps its title, writers, copyright line and CCLI song number.
   US and EU law restrict knowingly removing copyright information (source 28).
3. No bulk or automated downloading from SongSelect or PraiseCharts, and no shared logins (source 25).
4. A hymn is public domain only when its words, tune and arrangement all are.
   In the US that means published more than 95 years ago (from 2027, 1931 or earlier; source 27).
   In the EU it also means every writer of the words and the tune died more than 70 years ago (life plus 70): the bundled library applies both tests, so a hymn free in the US but protected in the EU (such as Great Is Thy Faithfulness) stays out.
   Songs under a Creative Commons licence (CC BY 3.0, C. Michael Pilato; CC BY 4.0, Keith T Hopkins) are bundled only with the licence's credit line shown on the chart, with the writer's copyright notice kept, and the chart shareable as text.
   A modern song is also bundled when its writer puts it in the public domain in writing: in the writer's own repository, or in a published record of the writer's written confirmation, such as a score file that records it, because the two tests above do not reach a song that is not yet old; it carries the starter credit line, and the dedication is named in this section.
5. The same rule holds for a traditional folk song: many well-known versions have newer, copyrighted words or arrangements, so each one's words get a check before it joins the starter library (Inference).
6. Only the owner adds a song to the licensed catalog, from Owner admin, with who licensed it, a reference to the licence and when it ends.
   A church sees a catalog song in Library under Catalog, with who licensed it and until when under the chart; nobody in a group can change, delete or copy it.
   When its licence ends, or the switch goes off, it leaves Library, and a date that already plays it keeps it on every phone of the church, a new one too; no other church can read it then.
7. Bands have no licence like CCLI.
   A band's songs stay in its private library, the app ships no copyrighted songs, and a published takedown address removes a reported song (Inference, risk 14).
8. A song always writes the word God with a capital G: whole-word "god", "god's" and "god-fearing" become "God", "God's" and "God-fearing" in a title, a subtitle, a comment, the lyrics and the stage note, whether the song is typed, imported, synced or already saved (PLS-783).
   "gods", "godly" and "godhead" stay.
   Credits, writers and CCLI numbers stay as written (rule 2).

**Copyright check of the traditional songs.**
The app bundles only the traditional songs below whose words passed this check.
The three earlier passes left the starter library's list with the other first starter songs in PLS-445; the app keeps them for a Sunday or setlist that already uses one.
Eight spirituals are bundled, three from PLS-708 batch 1 and five from PLS-726, in the last eight rows.
The check reads the earliest printed words that sources give (sources 45 to 49) and asks whether the bundled text and chords depend on a copyrighted version.
The passes that used only secondary sources (the first three rows, Balm in Gilead, I Want to Be a Christian and Steal Away) should be confirmed by the owner or a copyright adviser before public release.

| Song (bundled version) | Earliest printed words | Result |
|---|---|---|
| Wayfaring Stranger (Em) | 1858, in Bever's *Christian Songster* (source 45) | Passed. Words public domain; the text is the traditional verses. |
| Scarborough Fair (Am) | 1891, Kidson's *Traditional Tunes* (source 46) | Passed. Words public domain. Sharp's arrangements and the 1966 recording's arrangement are not used; the chords are the owner's own. |
| Down to the River to Pray (D) | 1867, *Slave Songs of the United States* (source 47) | Passed. Words and tune public domain. |
| House of the Rising Sun (Am) | Earliest recording 1933, Ashley and Foster (source 48) | Not cleared, removed. The text is traditional, but the best-known arrangement (the 1964 Animals recording) is copyrighted, and the bundled chord pattern could not be shown independent of it. |
| When the Saints Go Marching In (F) | The 1896 hymn is a different song; the traditional text dates from the early 1900s (source 49) | Not cleared, removed. The earliest printing of the bundled text was not found. |
| There Is a Balm in Gilead (F) | 1907, Work, *Folk Songs of the American Negro*, as Hymnary transcribes it (the scan was not read) | Passed, unverified at the scan. Words public domain; the bundled text is the refrain and three stanzas of that printing. |
| Lord, I Want to Be a Christian (Eb) | 1907, as dated by the PLS-708 list (printing not re-read) | Passed on the list's date. Words public domain. |
| Steal Away to Jesus (F) | 1872, as dated by the PLS-708 list (printing not re-read) | Passed on the list's date. Words public domain. |
| Let Us Break Bread Together (F) | 1925, *Saint Helena Island Spirituals* (notated by Ballanta), and 1926, Johnson's *Second Book of Negro Spirituals*, both read on archive.org | Passed. Words and melody traditional; the Johnsons died in 1938 and 1954. |
| Standin' in the Need of Prayer (F) | 1907, Work, *Folk Songs of the American Negro, No. 2*, read on archive.org | Passed. Words and melody traditional. |
| Give Me Jesus (Dm) | 1872, *Jubilee Songs: Complete* (Fisk Jubilee Singers; the scan read is a 1874 copy), read on archive.org | Passed. Words and melody traditional; the stanzas are read from the OCR text, the first stanza's wording and the chorus partly garbled there. |
| Rise Up, Shepherd, and Follow (D) | 1909, Hampton's *Religious Folk Songs of the Negro*, read on archive.org | Passed. Words and melody traditional; the bundled words are the Cyber Hymnal's modern spelling of that text. |
| My Lord, What a Morning (F) | 1901, Hampton's *Cabin and Plantation Songs*, read on archive.org | Passed. Words and melody traditional; Burleigh's arrangement is not used. |

A removed song can come back only after its words pass this check again, with the bundled version and its earliest printing named in this table.

**Batch 4 of the scouted hymns (PLS-723).**
PLS-708's batch 4 held 215 hymns whose rights rested on the hymnals' printed credits alone.
A hymn joined the Songbook only when every writer, translator and tune composer was shown dead by 1955 and the words and the tune were published by 1930, with a source beside the hymnal index for each name.
For the words, the Cyber Hymnal page for the same text (its first line and title match the hymnal index) names each writer and translator, and that site's person page gives the lifespan.
One text has no writer to date: the unsigned text first printed in 1846 (Praise We the Lord This Day).
It passes on its publication date alone, the life-plus-70 test having no person to apply to.
For the tune, the list's tune had to have a composer whose lifespan a hymnary.org person page gives; arrangers do not count.
Each person's lifespan and the page read for it are in docs/songbook-batch4-decisions.json.
A first, program-made pass over each tune's MIDI file chose which hymns stayed: a hymn went on only when that file could be read, its stanza fitted the tune's notes and its chart opened and ended in its key.
The two hymns whose list entry is a first line rather than a tune name (O the Bitter Shame and Sorrow, Awake, My Soul, in Joyful Lays) keep the tune their page prints.
Each chart that joined was then rewritten from a printed score of its tune, read note by note; the same file records which score.
Key and time come from that score, and tempo from the score where it prints one; otherwise the tempo was chosen by hand.
Chords are named from the score's four parts: where the harmony moves faster than a band can follow, a chart keeps the chords on the strong beats and at each line's close.
Every verse puts the same chords on the same syllables, with the few elided or drawn-out lines divided one by one, and the lyrics equal the page's text, including its dashes and hyphens.
22 hymns joined.
Corrections found on the way: Jean-Baptiste de Santeuil wrote the 1686 Latin words of Captains of the Saintly Band, whose list tune is HARTS; the page's tune for it, UNIVERSITY COLLEGE, is by Gauntlett; John Brownlie translated The King Shall Come from the anonymous Greek; three typos on the Cyber Hymnal pages are corrected in the charts ("Bid her bear", "deep in debt", "O may my last expiring breath").
Of the 81 hymns an earlier pass kept, 59 stayed out at first: 23 whose list tune has no MIDI score that the first pass could read, 2 whose list tune composer no second source dates or ties to the tune (Jonathan C. Woodman, STATE STREET; Isaac Smith, FALCON STREET), 33 whose first-pass chart did not fit the list tune's score, ended or opened off its key, or put different chords on the same line in different verses, and 1 (Hail, Gladdening Light) whose page text is a later reworking by an unnamed hand, not the Keble translation it credits (the left-out ids are in the unit test).
PLS-1022 later charted 37 of them and PLS-1026 5 more (next two paragraphs).
The earlier five that failed review (pages for a different text, an altered psalter text or an unnamed editor, and a text printed after 1930) also stay out.
The 58 hymns with no page found were searched again under PLS-985 (three paragraphs below).
Thine Is the Glory stays held until its 1930 printing is read.

**Batch 4 hymns left out for their charts (PLS-1022).**
56 of the 59 batch 4 hymns that stayed out were left out only for their chart.
Each was taken up again from a printed score of its list tune: the Cyber Hymnal's score (its PDF read against its MIDI file; the first pass often missed it because the site files the tune under another name, such as NUN DANKET ALL as Gräfenberg) or a page image of a hymnal printed by 1930.
The chart rules are those of the paragraph above.
A named composer's dates come from a hymnary.org or Cyber Hymnal person page or the heading of the Cyber Hymnal score; a traditional or anonymous tune (seven of them) passes on a printing by 1930, and its credit names the tune alone.
The harmony each chart follows was printed by 1930 or is the Cyber Hymnal's public-domain setting.
Where a page splits a line the list tune sings as one, or prints a repeat that only another tune sings, the chart follows the list tune and docs/songbook-batch4-decisions.json names the printing that shows it.
37 hymns joined.
12 stay out because the list tune cannot carry a chart of these words: it does not fit their metre (OXFORD NEW, NUN FREUT EUCH, ERSCHIENEN IST DER HERRLICH TAG, OZREM), it is unmeasured plainsong (PANGE LINGUA, VERBUM SUPERNUM), it has no harmony printed by 1930 (WIE LIEBLICH IST DER MAIEN, O WALY WALY) or none by an arranger who died by 1955 (REPTON, made a hymn tune in 1924 by George Gilbert Stocks, who died in 1960), two of its refrain lines are sung in unison with no harmony to read (George J. Webb's tune for Let Every Heart Rejoice and Sing), or its composer has no death year in any source found (EXULTATION, WORSLEY).
7 are not charted yet (CONTRITION, LYDIA, IST GOTT FÜR MICH, KINGSLAND, LUCKINGTON, FAITHFUL, NÜRNBERG); the decisions file names the printed scores found for them so far.
Where the first pass was wrong: 12 of the hymns it marked as having no readable score had one, and 25 whose chart it said did not fit had a fault in the program-made chart, not in the tune; for four hymns the real fault is that the list tune does not fit the words, which the first pass recorded as a chart fault or a missing score (OXFORD NEW comes from a different Charles Wesley hymn with the same first line); the Cyber Hymnal's tune called Contrition is a different tune from the list's (William H. Oakley's, in irregular metre); the list's source for O WALY WALY, an Appalachian melody of 1859, is wrong, as it is an English folk song first printed as a hymn tune in the 1970s.
Three credits on the pages needed correcting: Spread, O Spread, Thou Mighty Word is by Jonathan F. Bahnmaier, Spirit Divine, Attend Our Prayers is Andrew Reed's text as adapted by Samuel Longfellow, and Before Jehovah's Awful Throne is Isaac Watts's text as adapted by John Wesley.

**The last batch 4 hymns not charted yet (PLS-1026).**
The 7 hymns PLS-1022 recorded as not charted yet were read from page images of hymnals printed by 1930, by the rules above.
5 joined: What Various Hindrances We Meet to CONTRITION (Christian Knorr von Rosenroth's tune, printed as Old 29th in the Moravian Church's Liturgy and Hymns of 1908), Jesus! the Name High over All to LYDIA (The Song Companion to the Scriptures, 1911, no. 459, which prints the words under the notes and sings each verse's last line twice, as the chart does), Lord, Be Thy Word My Rule to KINGSLAND (The Oxford Hymn Book, 1908, no. 58), Let All the World in Every Corner Sing to LUCKINGTON (Basil Harwood's own setting in The Oxford Hymn Book, 1908, no. 238) and The Heavens Declare Thy Glory to FAITHFUL (The American Student Hymnal, 1928, no. 64).
2 stay out: no four-part printing of IST GOTT FÜR MICH by 1930 was found (The Harvard University Hymn Book of 1926, no. 285, prints Bach's KEINEN HAT GOTT VERLASSEN, another form of the same 1609 melody whose pickups and seventh line differ, so its chords would clash with the list tune), and NÜRNBERG exists as a hymn tune only in John Wilson's adaptation of 1936 (he died in 1992).
Where PLS-1022 was wrong: it took the Harvard 1926 setting to be IST GOTT FÜR MICH.

**The songs free from 1 January 2027 (PLS-725).**
Five of the six songs PLS-708 listed as held until 1 January 2027 joined the library, with the captain's word to add them before that date because the app ships after it.
On that date the two tests of rule 4 read: published 1931 or earlier in the United States (95 years), and every writer of the words and the tune dead by 1956 in the EU (life plus 70).
*Lift High the Cross* (Kitchin's words as modified by Michael R. Newbolt, d. 1956, in 1916; Sydney H. Nicholson's CRUCIFER, 1916), *At Calvary* (William R. Newell, d. 1956, 1895; Daniel B. Towner's tune) and *One Day* and *Is It the Crowning Day?* (words by J. Wilbur Chapman, d. 1918, and Henry Ostrom, d. 1941, in 1908 or 1910; both tunes by Charles H. Marsh, d. 1956, first printed in 1910 and 1911) pass on the Cyber Hymnal pages and the hymnals' credits.
*Lord of All Hopefulness* (Jan Struther, d. 1953, first printed in the 1931 enlarged *Songs of Praise*) passes on the printing year alone and its words come from the University of Pennsylvania's Celebration of Women Writers page, which carries the estate's copyright notice and Oxford University Press as the first publisher: the notice does not change the date test, but a rights holder may still object, and its tune is the Irish melody SLANE in its Cyber Hymnal setting.
Each chart's words are copied from the page and its chords are written from the tune's printed melody.
*Good Christians All, Rejoice and Sing* (Cyril A. Alington, d. 1955, 1931) stays out: no page that prints his own words could be read (Hymnary is behind a bot challenge, and the Cyber Hymnal has no page), and later hymnals print Norman Mealy's changes.
The title *At Calvary (I Am Free)*, a 2014 reworking by C. Michael Pilato, stays with PLS-347's written yes.

**Batch 4 hymns with no Cyber Hymnal page (PLS-985).**
For 58 batch 4 hymns the list found no Cyber Hymnal page, so their words had no second source.
Each was searched again: on the Cyber Hymnal under its writer's own title or first line (24 had a page there, most under an older first line that later hymnals altered, such as Caswall's Hark!
An Awful Voice Is Sounding for Hark!
A Thrilling Voice, and Oft in Sorrow, Oft in Woe for Oft in Danger), and in hymnals and collections printed by 1930, read from page images (The English Hymnal 1906, Hymns Ancient and Modern 1889, the Evangelical Lutheran Hymn-Book 1909, the Moravian hymnal of 1920, St. Basil's Hymnal 1918, Olney Hymns, Watts's Divine and Moral Songs, and Thomas Sharp's 1825 study of the Coventry pageants for the Coventry Carol).
A hymn joined under the batch 4 rule and the chart rules above.
Where a page and an older printing differ, the chart copies the older text, keeping its wording and spelling, and the title follows its first line.
Each kept hymn's text source, people's dates and score are in docs/songbook-batch4-decisions.json (text_source); the Cyber Hymnal has no person page for Friedrich Funcke or Salomon Liscovius, so their dates come from Julian's Dictionary of Hymnology (1907) and the 1920 Moravian hymnal.
23 hymns joined.
35 stay out: 4 repeat a Songbook hymn (At Evening, When the Sun Had Set; Christ Be with Me; Jesus, My Great High Priest; Hail the Blest Morn); 11 have only a different text, a text altered by an unnamed hand or written after 1930, or no printing by 1930 of the words the list gives; 2 have no hymn tune that can carry them (SICILIAN MARINERS is shorter than the stanza; Lead Me, Lord is a passage of an anthem); and 18 are not charted yet, with the printed score found or still needed named in the decisions file.
Corrections made on the way: two misprints on the Cyber Hymnal pages ("floes" for "flows", "on" for "own"), a full stop for a comma in the 1844 Watts printing, and "Allelua" for "Alleluia" in St. Basil's Hymnal.

**Openly licensed modern songs (PLS-724).**
Four songs of PLS-708's scouting are bundled.
*Here I Am* (Keith T Hopkins, 2002) is CC BY 4.0, as its publisher WorshipCommons records; its credit names the writer, the title, the writer's copyright notice, the licence and its link and the song's WorshipCommons page, and says the chart was adapted, like the CC BY 3.0 songs.
*Christ Is Our Cornerstone* (John Chandler's 1837 words with C. Michael Pilato's 2022 additions and tune), *Father, Hear the Prayer We Offer (Where You Lead)* (Love Maria Willis's words, Pilato's chorus and tune, 2018) and *I Place My Trust in God* (Dorothy Amstutz and Loren J. Kropf, 2007 to 2010) were put in the public domain by their writers: Pilato marks them so in his own repository, and the Open Hymnal Project recorded Amstutz's and Kropf's confirmation in 2011.
They carry the starter line `Public domain · Songbook`.
A writer's own dedication is the only source for the three.
No written yes from Pilato is held yet: PLS-737 asks for one, and its goal names only his 13 CC BY 3.0 songs.
The scouting's other leads were not added: the CC BY 3.0 tune CARLSBAD for *Sweet Is the Work* is listed on WorshipCommons with lyrics only and no score; the 62 texts by Susan H. Peterson are not public domain (she died in 2004); and the 76 scripture recordings have no scores to chart.

**Batch 1 of the free-song list (PLS-708).**
All 290 hymns of the list, each printed in 12 or more of the 54 current hymnals, joined the library.
Each passed both tests of rule 4 on two sources that agree: the hymnals' printed credits and the song's page on the Cyber Hymnal (hymntime.com).
The words are copied from that page, in the older wording where some hymnals print newer words; the chords are written from the melody line of the page's tune, never from a hymnal's harmony.
Seven joined later (PLS-755).
Five of them take their words from an older public-domain printing, read from its scan, because the page prints newer words: If Thou But Suffer God to Guide Thee from the Chorale Book for England (1863; the page prints a modern rewording), Built on the Rock from The Lutheran Hymnary (1913; the page prints a 1958 revision), That Eastertide with Joy Was Bright from Hymns Ancient and Modern (1868; the page prints a later reworking of the same Neale hymn), This Joyful Eastertide from The Cowley Carol Book (printed 1922; the page prints "care" for the book's "sin") and I Bind unto Myself Today from The English Hymnal (1906; its verse 8, "Christ be with me", is sung to DEIRDRE as the book prints it).
Brethren, We Have Met to Worship and Glory Be to the Father keep the page's words: read syllable by syllable, the melody lines up with the words, and the doxology makes a four-line chart.
Three spirituals (There Is a Balm in Gilead, Lord, I Want to Be a Christian and Steal Away to Jesus) pass on the dated printings in the traditional-songs table above.
The Balm in Gilead chart was brought to the wording of the 1907 printing as Hymnary transcribes it (refrain and three stanzas); that transcription is not proofed and the scan itself was not read, so the check is unverified at that point.

**The popular songs left unsettled by the scouting (PLS-726).**
Ten of the 26 songs printed in 12 or more hymnals pass and are bundled: the five spirituals in the table above; *Lift Every Voice and Sing* (James Weldon Johnson d. 1938, J. Rosamond Johnson d. 1954; published in 1900 by Jos.
W. Stern & Co., and Hymnary and the Library of Congress list it as public domain); *We Walk by Faith* (Alford, 1844, with Alexander R. Reinagle's tune BEATI IMMACULATI, about 1836, rather than the hymnals' Haugen tune); *O Splendor of God's Glory Bright* (Louis F. Benson's 1910 translation, which the Cyber Hymnal prints beside the composite text the hymnals use, with William Knapp's WAREHAM of 1738); *How Great Our Joy!*
(the first two stanzas and refrain, the part the Cyber Hymnal credits to Theodore Baker; its stanzas 3 and 4 have no named translator and are left out); and *The Angel Gabriel from Heaven Came* (Baring-Gould, d. 1924, text published in 1922; the Basque melody, not Pettman's arrangement).
Every one rests on the hymnals' credits, the Cyber Hymnal page and, for the spirituals, a book scan the crewmate read; the dates for *We Walk by Faith* (a "circa 1836" tune date), *How Great Our Joy!*
(Baker's 1895 Schirmer printing, not opened) and *Gabriel's Message* (1922 or 1923) come from secondary pages.
The other 16 stay out: *I Have Decided to Follow Jesus* (the melody's first printing is 1959), *Alleluia* (South African tune with living writers), *I Want Jesus to Walk with Me* (no printing found before 1956), *Kyrie Eleison*, *Lord, Have Mercy*, *Lamb of God*, *Dona Nobis Pacem*, *Amen* and *Rejoice in the Lord Always* (no dated printing, or a modern translation), *King of Kings* (living writers), *The Love of God* (Lehman's 1917 words and music are likely public domain, but no printing of 1930 or earlier was opened and the English third stanza's translator is unconfirmed), *Blessed Quietness* (the tune writer W. S. Marshall's death year is unknown), *God Is Love, Let Heaven Adore Him* and *Come, My Way, My Truth, My Life* (no 1930 printing of the tune with the words was found), *On Christmas Night All Christians Sing* (the tune's only early printing is Vaughan Williams's, who died in 1958; free from 1 January 2029), and *Every Time I Feel the Spirit* (the melody was not matched to its 1907 printing).

**Batch 2 of the free-song list (PLS-708).**
All 292 hymns printed in 5 to 11 of the 54 current hymnals are in the library, under the same rules as batch 1: both tests on two agreeing sources, words copied from the song's Cyber Hymnal page, chords written from the melody of a checked score.
Each song's first line, credits and score were compared with the list before it was written, because this batch was not read song by song when the list was made.
215 came first; the other 77 followed in PLS-986.
For 72 of them the page's main score is another tune than the one the list names, so each was charted from a score of the named tune itself (an alternate score on the same page, or the page of another text sung to that tune), except two whose named tune does not fit the words: Praise to God, Immortal Praise keeps the page's NUREMBERG instead of DIX, and Welcome, Happy Morning! keeps the page's FORTUNATUS (Sullivan) instead of ST. ALBAN, each passing both tests itself.
The other 5 were held for a rewording, an added reviser or another composer, and each passes with the original words or with the added writer named: the first printings of Conder's 'Tis Not That I Did Choose Thee and Cawood's Almighty God, Thy Word Is Cast, Walter's three stanzas of I Would Be True without Harlow's later three, Love M. Willis's Father, Hear the Prayer We Offer as Samuel Longfellow (died 1892) altered it, and Blessed Be the Name with Ralph E. Hudson (died 1901) named for its tune.
The chords of this batch were placed from the melody phrase by phrase, not bar by bar, and have had no musician's proofread.

**Batch 3 of the free-song list (PLS-708).**
389 hymns printed in 2 to 4 of the 54 current hymnals joined the library, built the way batch 1 was: both tests of rule 4 on the hymnals' printed credits and the Cyber Hymnal page, the words copied from the page, the chords written from the melody line of a tune and never from a hymnal's harmony.
Three of the list's 392 stay out: *The Snow Lay on the Ground* (its page shows no first printing before 1931) and two hymns of 28 and 32 stanzas, too long for a chart.
Three things differ from batch 1 and are not yet checked by hand.
First, nobody read these songs one by one: a script compared each hymnal's first line and title with the page and found no different hymn under a shared first line, but a reader should still proof the words.
Second, many hymnals print a different tune from the one on the page; where the page's tune could be read from its score file, the chart uses the tune the credit names, and the credit says which.
Third, for 23 songs the score's notes and the words line up poorly, so the chord changes are approximate, and *Rejoice Today with One Accord* is charted by hand from the pattern of *A Mighty Fortress*, because its score file was missing.
Where a page leaves a year or a writer unnamed (the 1912 United Presbyterian Psalter, the 1650 Scottish Psalter, anonymous translators) the credit leaves it out, and the song stays in on the rule that it was printed by 1930.
*Dearest Jesu, We Are Here* was charted again from the score of LIEBSTER JESU that its page links (Ahle, 1664), because its first chart was keyed in E minor with B7 opening most lines, while the tune is in G major.
It is now in G at the score's tempo of 110, with chords named from the score's four parts on the strong beats, and on the held note that closes a line the chord leading into its last one, the same on every verse.
The other 48 batch 3 charts keyed in a minor key were then checked against the scores their pages link.
23 are right: their tunes are in that minor key.
24 were keyed in the relative minor of a tune in a major key, and were charted again the same way, in the score's major key and at its tempo; a fermata inside a line also takes a chord, and a diminished chord that stands for a dominant seventh is written as that seventh.
*Faith of Our Mothers* moves to G, a tone above its ST. CATHERINE score in F, so it keeps the range it was charted in.
The last of the 48, *Awake and Sing the Song*, was charted again from the first printing of its tune ST. ETHELWALD, William Henry Monk's own four parts in *Hymns Ancient and Modern* (1861), no. 181: the tune is in G major there and in the 1875 and 1909 editions of that hymnal.
It is now in G at its earlier tempo, as the score prints none, with the score's chord under each line's first note and on the strong beats, and on the held note that closes a line the chord leading into it, the same on all 14 verses.

---

## 9. Pricing: free for now

- PraiseLineup is free for now, so real users can use it first: no purchase, no subscription, no song limit and no Plus screen.
- Anyone joins any group free.
  Churches stay free, with no member limit and no locked church feature (owner's decision, round 3).
- Signing in syncs a person's own songs between their devices.
- No payment work (Plus, a band purchase or any in-app purchase) is filed or started until the owner decides on payments and asks for a plan.
- The Plus code built in piece 6 stays in the app behind a build-time switch that is off.
  The server is never used to switch purchases on (App Store guideline 2.5.19).
- The earlier price decisions are in section 14.
- **Running costs:** Apple Developer Program ($99 a year) and the yearly renewal of the domain praiselineup.com.
  Hosting stays inside the free allowances of Google Cloud Run and Neon (owner's answer, Q13; sources 34 and 35), except about $0.10 a month for one extra timer.
  - Google asks for a billing card even for the free allowance (source 34).
  - Outbound data from the Netherlands is outside Google's free allowance; text-only charts should keep it to cents a month (Inference).
  - A budget alert at 1 euro warns before any real bill.
- **Wording:** the App Store page says "free to download".
  It never promises "free forever" for bands.

---

## 10. Privacy, safety and App Store rules

- **Just me needs no account and sends nothing to PraiseLineup.**
  Songs, setlists and settings stay on the device.
  Looking up a recording or its timing sends the song's title and artist to the service asked (Apple Music, Spotify, LRCLIB, ReccoBeats), and reading a web page loads that page.
- **Special-category data (Inference, needs a legal check):** membership of a church worship team and prayer requests reveal religious beliefs, a special category under GDPR Article 9. A band group carries no such data unless its members write it.
  - Host the backend in the EU: the server in the Netherlands, the database in Frankfurt (sources 35 and 36).
  - The owner runs the server and can technically read church data, so access is limited to the owner, never browsed, and logged.
  - Keep feed content and song notes out of analytics and logs.
  - Let the author or a leader remove a post, and remove a person's posts with their account.
    Posts no longer expire (task PLS-7).
  - A data processing agreement with the hosting provider.
- **Minimum age:** 16 to start or join any group.
  The Dutch age of digital consent is 16.
  Younger members come after a legal check (owner's answer, Q6).
  Just me asks no age, because nothing is sent to PraiseLineup.
- **App Store rules that shape v1** (source 13):
  - 1.2: user posts need filtering, reporting, blocking and a contact.
  - 3.1.1: does not apply while the app is free.
  - 4.8: an app that offers Google's sign-in also offers a private sign-in such as Sign in with Apple; the sign-in sheet shows Apple's first.
  - 5.1.1(v): account deletion in the app.
  - 5.2.1: proof of rights for third-party content.
- **Analytics:** anonymous signals only, and only while signed in (TelemetryDeck, which says it processes no personal data, source 29), plus counts from the backend.
  A signed-in phone also sends Apple's crash and slow-down reports to our own server, with no name or account.

---

## 11. Constraints

- One developer with AI help, about **5 hours a week** (owner's answer, Q8).
- Built in steps: requirements A to H for the owner's church first, then the six PraiseLineup pieces (section 12).
  All are built.
- Built from scratch: a native iOS app in `praiselineup` and a new backend in its own repository, `praiselineup-backend` (owner's decision).
  **The Worship Lineup web app, its code and its database are not changed.**
- No GPL code in the app.
  Chord logic is written new in Swift (ChordSheetJS, used by the web app, is GPL-2.0-only, source 30).
- Budget: Apple Developer Program ($99 a year) and the praiselineup.com domain.
  Hosting stays inside the free allowances until users outgrow them (owner's answer, Q13).
- The backend is written in Swift, the same language as the app (owner's answer, Q13).

---

## 12. Release plan

Work started on 27 October 2026.
The church app (A to H), the six PraiseLineup pieces and the extras of 6.3 are built and go to testers through TestFlight.
What is left is the App Store release (1.0.0): App Review, the store pages and the gate below.

- Gate before R2: the pilot criteria in section 5 pass, and 5 leaders outside the owner's church say they would use the app.

### 12.1 PraiseLineup, in six pieces

Each piece gives people something they can use on its own, and the risky parts got their own review (round 10).
All six are built.

| Piece | What it delivers | Where | Needs | Requirement |
|---|---|---|---|---|
| 1. Start as Just me | The new name; How will you play?; Just me with no sign-in; songs of your own | App | Nothing | I |
| 2. Paste chords and lyrics | Chords-above-words text becomes ChordPro | App | Nothing | J |
| 3. Bands as a kind of group | Church or band kind; Start your band; words, feed and pushes by kind; setlist replaces lineup | Server and app | 1 | K |
| 4. Several groups, one Home | Groups kept apart; Home; Library chips; Groups tab; join and leave | App | 3 | L |
| 5. Gigs, rehearsals and sets | Date kinds, places and sets; parts per group; stage mode across sets | Server and app | 3 | M |
| 6. Plus purchase and sync (purchase switched off) | Sync of your songs; one purchase, built and switched off | Server, app and App Store Connect | 1 | N |

- Left alone by all six: church features, stage mode's look and Tools.
- Later: Android (6.4).
  Payments are not planned.

---

## 13. Risks

| # | Risk | Mitigation |
|---|---|---|
| 1 | The App Store release waits on testing and the gate in section 12 | Release only from a passed full run (docs/RELEASING.md) |
| 2 | Song licensing limits what can ship | Three-layer library; credits kept; legal check of the songwriter permission letter |
| 3 | Free competition (WorshipTools, Planning Center) | Lead with team practice, not charts; churches stay free |
| 4 | Running a server with sensitive data (faith, prayer) | EU hosting, an access test for every server route, owner access logged, removal by the author or a leader, legal check |
| 5 | Hosting costs with no income | Free allowances on Cloud Run and Neon; a 1 euro budget alert; pay only when use grows |
| 6 | Charging later disappoints people who joined while it was free | Churches stay free (round 9); say "free for now", never "free forever" |
| 7 | Demand unproven | Interviews before R2 |
| 8 | The home screen may cut the name under the icon | PraiseLineup is short; check the label on a device after the rename |
| 9 | A Swift server is more code than a hosted backend | One written API contract (openapi.yaml), additive changes only and a minimum app version; Supabase's free plan stays the fallback (source 32) |
| 10 | Free hosting is slow after idle time or changes its terms | The app shows stored data at once; nightly backups; a database that can move to any Postgres host |
| 11 | The name PraiseLineup says nothing about chords or setlists | The App Store title and subtitle carry the search words: "PraiseLineup: Chord Charts" with subtitle "Setlists and worship charts". See `docs/app-store/en.txt` and `nl.txt` for the listings. |
| 12 | The name can sound like a lessons app | Welcome and the store page say what it is: charts, a click and a stage view |
| 13 | A knockout search on 9 November 2026 (TMview, WIPO Global Brand Database, UK, EU and Benelux registers) found a UK word mark, UK00003197501, for app software (class 9), whose owner was dissolved in 2019; it is due to lapse on 18 November 2026. An EU logo mark, 013650798, runs to 2035 for instrument accessories, retail and rental (classes 15, 35, 41): not software, but close. No live US mark for software was found; JUBAL HOUSE (US 77483295) is music publishing (class 41). The Philippine office's search would not load. This is not a full clearance search | File PraiseLineup in the EU for classes 9 and 42 before the App Store release (about €900 in office fees; the owner's decision), and run a full clearance search before filing |
| 14 | Bands have no licence like CCLI, and songs they add may be copyrighted | Private group libraries; no copyrighted songs shipped; a published takedown address (section 8) |
| 15 | A band signs up as a church to stay free | Accepted while Band is free; band-only words and gigs make a church a poor fit for a band (round 9) |
| 16 | Set aside until payments are decided | - |
| 17 | A band needs every member in, so an iPhone-only app limits bands | Android later (6.4) |
| 18 | Several groups per person multiply the sync and access cases | Access tests per group on the server; the app keeps each group's rows apart in its one store (TECH-SPEC section 22) |

---

## 14. Decisions

**Taken by the owner**

- Name: the app was renamed in round 8, replacing its round 7 name.
  It is now PraiseLineup.
- Prayer and devotions: inside this app, team members only.
- Build from scratch; do not touch the Worship Lineup web app.
- A separate backend repository; `praiselineup` holds the iOS app (frontend).
  This replaces the round 2 question about iCloud (Q10).
- Free for now, with no limits.
  This replaced the round 1 answer to Q7.
  Rounds 9 and 10 added Plus, a one-time $14.99 purchase, and a Band purchase ($49.99 once per band, Q18) for later.
- Free for now (after round 10): PraiseLineup is free so real users can use it first, and no payment work is filed or started until the owner decides on payments and asks for a plan.
  This sets the Plus and Band answers of rounds 9 and 10 aside.
- This PRD is now stored in `praiselineup` as `docs/PRD.md`.
  Use it to generate the design.
- Free monthly bill until there are many users; the backend in Swift, like the app (round 4, Q13).

**Round 1 answers**

| # | Question | Owner's answer |
|---|---|---|
| Q1 | Which scope should v1 have? | A, practice core; backing band in v1.1 |
| Q2 | "All Christian worship activities" means? | Every worship group in a church (several teams, one library) |
| Q3 | Who sees "ready" marks? | The leader and the whole team |
| Q4 | How big is the starter library at launch? | 1182 public-domain, CC BY 3.0 and CC BY 4.0 songs from approved lists (105 from PLS-341, 4 from PLS-724, 290 from PLS-708 batch 1, 292 from its batch 2, 10 from PLS-726, 389 from batch 3, 87 from batch 4, 5 from PLS-725); the eight bundled first by the owner left the list in PLS-445 |
| Q5 | How do Android members join at launch? | Replaced: the web app answer conflicts with "don't touch worship lineup", so Android comes later |
| Q6 | Minimum age? | 16 and over; younger members after a legal check |
| Q7 | What does a church get before and after paying? | Replaced in round 3: free for now, no limits |
| Q8 | Hours a week for the build? | About 5 |
| Q9 | What should the vault hold? | Rename "WT Lineup 2.0" to the app's round 7 name and keep copies of the documents there; Idea.md unchanged |

**Round 4 answer**

| # | Question | Owner's answer |
|---|---|---|
| Q13 | Which backend technology? | A Swift server, the same language as the app, with a free monthly bill until there are many users. This draft uses Vapor on Google Cloud Run with a Neon Postgres database (assumption 12) |

**Round 8 answers: the name and the shape (PRE-95, 2 November 2026)**

| Question | Owner's answer |
|---|---|
| What is the app called? | Named in round 8 after Psalm 33:3 (now PraiseLineup). The owner asked for a name "related in the bible but can be applicable to others" |
| Who is it for? | One app with three ways to start: Just me, a band, a church team |

**Round 9 answers: prices (PRE-96, 2 November 2026)**

| Question | Owner's answer |
|---|---|
| Do churches pay? | No. Churches stay free |
| When do bands start paying? | Once the Android app is out, because a band needs every member in |
| What does a pay-once price cost? | About two years of the yearly price. Round 10 then dropped the monthly and yearly prices |

**Round 10 answers: direction B (PRE-98, 2 November 2026)**

| Question | Owner's answer |
|---|---|
| How does a person in several groups find their next date? | Direction B, one agenda: your own songs, any number of groups, and one Lineup listing every group's dates |
| Does Just me need an account? | No. Sign in (Apple or Google) only to start or join a group, or to buy Plus |
| What happens to your song in a group? | The group gets its own copy |
| What goes in a band's feed? | Announcements and notes, with no prayer or devotions |
| What comes first in a band's schedule? | Gigs and rehearsals, with a place and several sets, and each group's own parts |
| What are the starter songs? | Public-domain hymns, traditional songs and Creative Commons (CC BY 3.0 and CC BY 4.0) worship songs from the approved list; the eight bundled originals left the list in PLS-445 |
| What is the first tab called? | It follows the group: Practice, Gigs, Sunday, or Lineup for two or more groups |
| When can a person be in several groups at once? | In piece 4, right after bands, with joining and leaving |
| What are a date's songs called? | Lineup is the tab; a date's songs are its setlist, for churches too ("Setlist · 5 songs") |
| How does paying once work? | Free download; Plus is one $14.99 purchase with no subscriptions. Churches and joining stay free |

**The first and last tab's names (issue #1268, December 2026)**

These replace round 10's answer to "What is the first tab called?" and the names Lineup, Band and Team for a tab.

| Question | Owner's answer |
|---|---|
| What is the first tab called? | Home for everyone. The titles This Sunday, Next gig and Practice stay, and the page of two or more groups is titled Home |
| What is the last tab called? | Groups for everyone. With one group it still opens that group's page |

**Recommended answers in use.**
The app follows these; the owner can still change them.
Q18 is set aside: payments are not decided.

| # | Question | Recommended answer |
|---|---|---|
| Q11 | What ships first at 5 hours a week? | Three releases: your church on TestFlight, then the App Store, then practice tools and the feed |
| Q12 | Do the owner's church songs move from Worship Lineup? | No. They are imported from the church's own SongSelect chord sheets (PDF), which hold the same songs; nothing in Worship Lineup changes or is read |
| Q14 | What is the backend repository called? | `praiselineup-backend` |
| Q15 | Who can add songs to a church's library? | Leaders and church admins; members ask for songs through song requests in v1.1 |
| Q16 | While the metronome plays, how does the chart follow the beat? | Beat lights and auto-scroll in v1. Lighting up each chord on its beat comes in v1.1 with the backing band, which needs the same beats per chord |
| Q17 | Who sees a note added to a song? | Only its author; a leader can share a note with the team on a setlist song |
| Q18 | How is Band sold, now that there are no subscriptions? | One $49.99 purchase per band, bought by its leader, for up to 10 people who all get Plus; sold once the Android app ships |

---

## 15. Assumptions

1. The App Store subtitle carries the search words the name lacks.
   The PraiseLineup listing is in `docs/app-store/en.txt` and `nl.txt` with name "PraiseLineup: Chord Charts" and subtitle "Setlists and worship charts" (or Dutch equivalent), which carries the search word "setlists" across all user audiences (assumption 25 resolved).
2. The team's iPhones and iPads can run iOS and iPadOS 27.0, the minimum version (not checked).
   The app is built with Xcode 27.1 or newer.
3. The owner's estimates: each hymn takes 15 to 30 minutes to chart.
   The bundled starter library now draws 1182 songs from approved lists (the 105 of PLS-341, PLS-724 for the four openly licensed modern songs, and the 290 of PLS-708 batch 1, 292 of its batch 2, 10 of PLS-726, 389 of its batch 3, 87 of its batch 4 and the 5 of PLS-725); the eight originally charted left its list in PLS-445.
4. Posts never expire; the author or a leader removes them (task PLS-7).
5. Work started on 27 October 2026.
6. Churches have no paywall and no member limit.
   While the app is free there is no purchase screen.
7. The church's songs come from its SongSelect chord sheets, not from the old app, so nothing of the old app is read or touched (Q12).
8. Chord code is written from scratch.
   The old web app's chord tests may be read as a checklist; no code is copied.
9. Set aside: the release plan no longer gives effort figures.
10. The design follows the design team's system in `design-system/` (delivered 28 October 2026).
    The PraiseLineup redesign builds on it (DESIGN-BRIEF.md).
11. Sign in with Apple is enough for every iPhone and iPad user, who has an Apple Account; Sign in with Google is offered beside it for people who would rather use their Google account.
    The two are separate accounts unless linked in Settings (PLS-265).
    Email codes need an email-sending service, so they come with Android.
12. The free hosts are Google Cloud Run (server, Netherlands) and Neon (database, Frankfurt).
    A card on file with Google is acceptable.
    Another free Swift host would change only the backend plan.
13. A key change in the library is personal.
    In a setlist the leader's key is the team's key, and a member's own key shows a "Not the team key" badge.
    Capo, lyrics only and text size are always personal.
14. Column choice, fit, text size and notes visibility are personal and remembered per song.
    Light or dark is chosen per device, so a phone can be light while the stage iPad is dark.
15. The smallest text size Fit may use is 14 points by default, adjustable in Settings.
    It needs checking on a music stand at the owner's church.
16. The design system stays, with three light themes: Volt by day (the default), Fresh evergreen and Sunrise.
    The app shows the PraiseLineup lockup (logo and reversed logo; PLS-214); its app icon follows the light theme (PLS-455).
17. Church groups keep every church feature: CCLI, SongSelect import, prayer requests and This Sunday.
18. Joining any group is free.
19. The 16-or-older check applies to starting or joining any group.
    Just me asks nothing, because nothing is sent to PraiseLineup.
20. The server keeps the owner's church's existing rows; renames run as migrations.
21. The iPhone wireframes stand for iPad too (7.2).
22. Set aside until payments are decided.
23. The app, its bundle identifier, its project and its repositories carry the name PraiseLineup.
24. "Setlist" replaced "lineup" for a date's songs (piece 3), so "Lineup" no longer means a date's songs (Inference).
25. The App Store listings for the new name, in every language.
    English: `docs/app-store/en.txt` with name "PraiseLineup: Chord Charts", subtitle "Setlists and worship charts", keywords, promotional text and description.
    Dutch: `docs/app-store/nl.txt` with equivalent text in Dutch.
    Privacy label: `docs/app-store/privacy-label.md`, which must stay in step with `ios/PraiseLineup/PrivacyInfo.xcprivacy`.

---

## 16. Not established

- Whether and how to charge anything: not decided, and not planned until the owner asks.
- Whether solo players and bands want one app that also serves churches; no interviews yet.
- What the Dutch CCLI licence covers for chord charts.
- Trademark availability for "PraiseLineup": a knockout search was run on 9 November 2026 (risk 13).
  It found a UK word mark that should lapse, and a live EU logo mark in instrument accessories and retail that does not cover software but is close.
  It is not a full clearance search, and the Philippine office's search would not load.
  The App Store title search (source 31) found no app with the round 7 name; none has been run for PraiseLineup.
- Whether the spirituals and the three retired songs that passed on secondary sources or unread scans (section 8) hold up against the original scans.
  House of the Rising Sun and When the Saints Go Marching In are not cleared and are not bundled.
- How a backing band generated from a chart sounds for worship styles.
- Whether the owner, as server operator, is a controller or a processor of church data under GDPR (legal check).

---

## 17. How Idea.md maps to this PRD

Of the 30 use cases in Idea.md:

- **24 ship in v1 as written.**
- **5 ship in v1 in a new shape:**
  - The song list with chords becomes church libraries plus the starter library.
  - Automatic Do Not Disturb becomes stage mode plus a Focus filter.
  - Spotify play-along becomes Listen: your own Spotify or Apple Music recording beside the chart, and open-in links (the own-audio player was removed in PLS-890).
  - The leader's karaoke key change and the backup's minus-one were first the own-audio player with key change, removed in PLS-890; sing-along versions in Listen stand in for minus-one, and changing a recording's key is not planned.
- **1 shipped in a new shape:** news of new songs from Christian artists became new releases from artists in the group's songs.

Members on Android, which Idea.md does not name, come after v1 (6.4).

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
38. BandHelper pricing, read 2026-11-02: https://www.bandhelper.com/main/pricing.html
39. OnSong group pricing, read 2026-11-02: https://onsongapp.com/pricing/group
40. WorshipTools pricing, read 2026-11-02: https://www.worshiptools.com/en-us/pricing
41. CCLI SongSelect pricing, read 2026-11-02: https://songselect.ccli.com/about/pricing
42. MultiTracks pricing (ChartBuilder, RehearsalMix), read 2026-11-02: https://www.multitracks.com/pricing/
43. Worship Online pricing, read 2026-11-02: https://worshiponline.com/pricing
44. US App Store pages for OnSong, Moises, Ultimate Guitar, forScore, iReal Pro, Set List Maker and SongbookPro, read 2026-11-02 (pricing research, PRE-96).
45. Wayfaring Stranger, 1858 in Joseph Bever's Christian Songster, as cited in Steel and Hulan, The Makers of the Sacred Harp (secondary, via Wikipedia): https://en.wikipedia.org/wiki/The_Wayfaring_Stranger_(song)
46. Scarborough Fair, words printed by Frank Kidson in Traditional Tunes (1891), as cited on Wikipedia (secondary): https://en.wikipedia.org/wiki/Scarborough_Fair_(ballad)
47. Down in the River to Pray, first published in Slave Songs of the United States (1867), as cited on Wikipedia and Hymnary (secondary): https://en.wikipedia.org/wiki/Down_to_the_River_to_Pray ; https://hymnary.org/hymn/BB2020/644
48. House of the Rising Sun, earliest recording 6 September 1933 (Ashley and Foster, Vocalion, as "Rising Sun Blues"), and the copyright question for the 1964 Animals arrangement, as summarised on Wikipedia (secondary; the arrangement point was not settled by the source): https://en.wikipedia.org/wiki/The_House_of_the_Rising_Sun
49. When the Saints Go Marching In: the 1896 hymn "When the Saints Are Marching In" (Purvis, music James Milton Black, Songs of the Soul No. 2) is a different song, per Hymnary; the traditional text developed in the early 1900s, per Wikipedia (secondary): https://hymnary.org/hymn/CYBER/7651 ; https://en.wikipedia.org/wiki/When_The_Saints_Go_Marching_In
