# Vision

Status: approved 2026-12-27
Size: large
Joined: 2026-12-27

`PraiseLineup` exists so that a musician or singer gets better at playing and singing the songs they play next, practises them in the right key and tempo, and plays them from a stage view that works offline.
It serves a person playing alone and a music team, and it turns their own songs and their team's dates into charts, a click, a tuner and a lineup.
It owns exactly one thing: the path from "what do I play next" to playing it well from a chart on the music stand.

## One app, for just me or a music team

Just me and a music team are one app, never separate products.
A music team is a band, a church team or a teacher with students, and the app calls each one a group.
A person is in any number of groups, and one page, Home, lists every group's dates, soonest first.
Home shows only what is next for the person, and repeats no action of another tab.
A group is private by default, and its leader may make it public so people can find it by its name; its songs, dates and feed stay with its members.
A person joins a group with an invite or by finding a public group, and the leader approves who belongs.
Leaders and members see the same screens, and any member can change a group song's chords, key, sections and timing for everyone.
Faith words, such as a verse of the day on the home page, show by default for Just me and every group, not only for a church team.
Just me works without an account; signing in, with Apple or Google, joins a group and syncs a person's songs and progress between their devices.
Churches are always free, and joining any group is free.
PraiseLineup is built for iPhone and iPad first; a web app and Android come next, on the same server.

## The stage is a focus mode

Stage mode is a focus mode: by default it shows only the song, its chords and the next song in the lineup.
Each person adds what they want on stage from stage mode's own settings, such as a key change, the metronome or the backing band.
Look and theme are the person's own choice, never fixed by the app.
Stage mode never interrupts: no notification, pop-up or sound of the app's own appears, and it helps the person silence calls and notifications for the set.
The only messages that reach stage mode are short texts teammates send each other during the set, such as Repeat chorus.
A reminder from the app never arrives during stage mode or in the hours before a date.
Stage mode works offline, and a missing connection never blocks it.
A song fits on one screen where it can, because hands are busy on instruments.
A new control must work with big, calm touch targets, Dynamic Type and VoiceOver.
Practice tools sit on the chart, not beside it: the click and the backing band, a looped section and its tempo ladder, key, capo, drawings and chord marks.
A chord on the chart may offer a short video lesson on how to play it, from a lesson partner.

## Practice is the person's own

Progress shows as plain words and counts, never as a score: no streaks, no leaderboards and no warning when a week falls short.
A ready mark is the one practice signal a band or church team shares.
Progress marks, practice days and practice tempos stay the person's own, and no setting shares them with a band or church leader.
In a teacher's group, the teacher sees each student's practice days for the songs the teacher sets.
The app never lowers a person's mark.
Chord timing a phone works out stays on that phone until a member saves it to the group's chart.

## Songs belong to whoever brought them

A group's songs stay in that group and never move to the Songbook or to another group.
The app ships no restrictively copyrighted songs; the Songbook holds public songs in every genre used for worship: public-domain songs, checked folk songs, and Creative Commons (CC BY 3.0 or 4.0) licensed songs.
The one exception is the licensed catalog: songs the owner licenses from their publisher or a song provider for every church, shown only to church groups and only while that licence runs, with who licensed them under each chart.
The Songbook is public, so anyone may copy a Songbook song into any group.
Each Songbook chart is read by hand against its source and credits its words and tune.
A song keeps its title, writers, copyright line and CCLI number.
Import reads sheets the person already holds, by PDF, photo or camera, and takes a whole library in one go.
The app never writes a chart from a recording, never downloads in bulk from a song provider and never shares a login.
Drawings, comments and chord marks stay private to the person who made them until that person shares them with the group.
A person may share a song of their own privately with people they choose, never as a public post.

## Scope

It is for growing: a person follows their own progress and practises each song to get better at playing an instrument, singing and leading worship, and a team plays together and encourages one another.
Tools may grow and new features may join as long as they help a person improve, such as discovering chords, how to play them and the different ways to play them on each instrument.
It is not a public chord library and not a public social network; feeds exist only inside a group.
It is not a streaming player or a play-along app: it plays your own recording from your own Spotify or Apple Music inside the app, the chord light follows only the click, and it opens the rest in their apps.
It is not a projection system for the congregation.
The server holds what a group shares and what a signed-in person carries between their own devices; a practice log and chord timing a phone has not saved to the group never reach it, except the practice days a teacher's group shows its teacher.
Analytics are anonymous counts, taken only while signed in, and never carry song titles, names, post text or notes; a public Songbook song's id may be counted, and a group's own song never is.
An outside service, such as a tempo or timed-lyrics lookup or a lesson partner, gets only what its answer needs, such as a song's title and artist, and a failed answer changes nothing.
Start over leaves none of the person's songs, choices or marks on the device.
The owner decides what the app is; the Product Requirements Document in `docs/PRD.md` holds features, and this file holds the limits that outlast any feature.

A change aligns when a musician or singer with their own songs is faster to a ready chart or better at playing or singing it, the stage view still works offline, and it stays inside the person's own group and licences.
A change should be resisted when it charges a church, shows a group's songs to another group, ships copyrighted songs without the owner's licence, adds public posting, turns practice into a score, shows a person's practice to anyone but their teacher, sends a person's practice or songs anywhere they did not choose, or adds an online-only step to the stage view.
