# PraiseLineup iOS app: Technical Specification (v1)

| | |
|---|---|
| **Repository** | `rojcarranza/praiselineup` (the frontend) |
| **Backend** | `rojcarranza/praiselineup-backend` (PRD Q14), described in its own `docs/TECH-SPEC.md` |
| **Owner** | Roj Carranza |
| **Name** | PraiseLineup (formerly named Jubal, Play Skillfully, Praise Everywhere and "WT Lineup 2.0"). The bundle identifier is `com.rojcarranza.praiselineup`; the Xcode project, module and targets are now `PraiseLineup` and the design-system prefix is `PL`. |
| **Status** | Draft, round 7, with as-built notes. Round 10 (2 November 2026) adds Just me, bands, several groups and Plus; section 22 lists what that changes, none of it built yet. Round 7 said: The backend is a Swift server (Vapor) on free hosting. Song toolbar and chord diagrams spelled out (section 9); metronome on every song screen (section 8); fit to one screen, columns, appearance and song notes (section 9). Parked while the PRD is finalized. Not built yet. |
| **Date** | 2026-11-02 (round 7: 2026-10-27) |
| **Companion** | [PRD.md](PRD.md) |
| **Old system** | Worship Lineup is not changed, connected or read. The church's songs come from its own SongSelect chord sheets (section 15). |

Labels: **Fact** comes from a source in section 23. **Inference** is a design judgement or an estimate.

---

## 1. Overview and principles

A native SwiftUI app for iPhone and iPad. It is a client of its own backend, `praiselineup-backend`, a Swift server on Vapor (PRD Q13), which owns the data, the access rules and notifications.

1. **The backend is the security boundary.** The app hides what a role cannot do, but the server's access checks decide.
2. **ChordPro is the single source of truth.** A song is stored once; every view (key, capo, Nashville, lyrics only, arrangement) is computed on the device.
3. **Sunday never breaks.** Stage mode reads only the local store. No network is needed on Sunday.
4. **No silent destructive operations.** Revisions on every chart save; archive instead of delete; "your version or theirs" on conflicts.
5. **No GPL in the app.** ChordKit is new Swift code; ChordSheetJS is GPL-2.0-only (source 1).
6. **One door to the backend.** Features call `ChurchStore`. Only the account and sync code call `APIClient`.
7. **One purchase, no subscriptions.** Plus is a single non-consumable StoreKit 2 product (PRD section 9, section 22). No subscription, trial or paywall code, and a church member never meets a purchase screen unless they open Plus. Round 7 had no StoreKit at all.

---

## 2. Stack

| Layer | Choice | Why |
|---|---|---|
| Language and UI | Swift 6, SwiftUI, Observation; iOS and iPadOS 27.0 minimum, built with Xcode 27.1; Liquid Glass through `glassEffect` with no older fallback | Native performance and Apple frameworks. Assumption: the team's devices run 27.0 or later |
| Type | Figtree (text) and Newsreader (large titles), static TTF files with their OFL texts in the app bundle (`ios/PraiseLineup/DesignSystem/Fonts`) | The design system's choice (PRE-9). Figtree is generated from its OFL variable source, because the delivered woff2 held a single weight |
| Design tokens | `ios/Tools/generate_tokens.py` turns `design-system/delivered/tokens/*.css` into `DesignTokens.generated.swift`; a unit test re-reads the CSS and fails on any difference | One source for colours, sizes and timings |
| Backend client | `APIClient` (`ios/PraiseLineup/Account/APIClient.swift`), written by hand over URLSession | The app does not use a generated client; see section 17 |
| Local store | As built: one JSON file, `church.json` in Application Support, written atomically by `ChurchStore`, with the outbox inside it. GRDB was the plan (Inference, section 21) and is not used. | Offline store and outbox; see [ARCHITECTURE.md](ARCHITECTURE.md) |
| Audio | AVAudioEngine; AVAudioUnitTimePitch; AVAudioPlayerNode | Sample-accurate click, tuner input, key and tempo change on owned audio (source 2) |
| Chord engine | `ChordKit`, new Swift code; as built a folder in the app target (`ios/PraiseLineup/ChordKit`), not a Swift package (section 4) | No GPL dependency (source 1) |
| Chord diagrams | chords-db JSON (MIT, source 1), bundled | Open guitar and ukulele fingering data, corrected and extended by `ios/Tools/patch_chords.py`; the piano keyboard is worked out from the chord, with no data |
| Sign-in | AuthenticationServices (Sign in with Apple; Google's sign-in page in the system's web sign-in sheet) | The Apple or Google token is exchanged for the server's session token (backend spec section 9) |
| Push | APNs registration; tokens sent to `PUT /devices/{token}` | Sent by the backend; a push also triggers a fetch |
| Calendar | EventKit | Writes the member's services into their own calendar |
| Analytics | TelemetryDeck HTTP intake, no SDK (section 14) | Anonymous signals; no personal data (source 3) |
| Focus | App Intents `SetFocusFilterIntent` | The only Focus hook apps get (source 4) |
| Session token storage | Keychain | Never in user defaults or files |
| Android later | Skip (free and open source since January 2026, source 5) | Reuses SwiftUI code on the same backend |
| CI | no-mistakes gate on the owner's Mac (`.no-mistakes.yaml`) | Checks and unit tests before push; TestFlight builds from the same Mac |

---

## 3. Architecture

This is the planned architecture. As built, the local store is one JSON file with the outbox inside it, not GRDB (section 2); [ARCHITECTURE.md](ARCHITECTURE.md) has the as-built diagram.

```
+--------------------------------------+        +--------------------------------------+
| PraiseLineup (iPhone, iPad)          |        | praiselineup-backend       |
| repo: praiselineup         |        | Swift server (Vapor)                 |
|                                      |  HTTPS |  Google Cloud Run, Netherlands       |
|  Features: Sunday, Library,          | <----> |                                      |
|  Practice, Team, Settings, Admin     |  JSON  |  openapi.yaml: one contract          |
|                                      |        |  Access checks on every route        |
|  ChurchStore (interface)             |        |  Apple and Google sign-in, sessions  |
|   Backend: APIClient                 |        |  /changes feed, song versions        |
|   SyncStore: GRDB + outbox           |        |  Daily cleanup of old invites       |
|  ChordKit | PracticeAudio            |        |  Postgres: Neon, Frankfurt           |
+--------------------------------------+        +--------------------------------------+
     |           |            |              ^               |
     v           v            v              |  push says    v
  EventKit   TelemetryDeck   Focus filter    +-- "fetch" -- APNs
 (calendar)  (anonymous)     (Stage)                  (notifications)

+--------------------------------------+
| Worship Lineup web app + database    |
|  UNTOUCHED. Songs read once from a   |
|  downloaded file (section 15).       |
+--------------------------------------+
```

---

## 4. Repository layout

This is the planned layout. As built, the modules are folders in the app target under `ios/PraiseLineup/`, and the only Swift package is Spotify's SDK; [ARCHITECTURE.md](ARCHITECTURE.md) lists the folders as built.

```
praiselineup/
  App/                          # app target, entry, navigation (tab bar, iPad sidebar)
  Packages/
    Domain/                     # models, roles, rules as pure functions
    ChordKit/                   # parse, transpose, capo, Nashville, arrangement
    PracticeAudio/              # metronome, tuner, own-audio player
    Backend/                    # ChurchStore over APIClient; session token in Keychain
    SyncStore/                  # GRDB schema, outbox, change fetch
  Features/                     # Sunday, Library, Practice, Team, Settings, Admin, Onboarding
  docs/                         # PRD.md, TECH-SPEC.md
```

Rule: views and features call `ChurchStore`. Only the account and sync code call `APIClient`.

---

## 5. Modules

| Module | Responsibility |
|---|---|
| Domain | Church, Team, Member, Song, Lineup, Rota, Post; role rules as pure functions with unit tests |
| ChordKit | ChordPro parse; transpose with correct sharps and flats; capo; Nashville; lyrics only; arrangement expansion; credits directives |
| ChordDiagrams | Guitar and ukulele fingerings and alternatives per chord from chords-db, bundled so they work offline, corrected where a fingering sounded notes outside its chord, a reader that turns any spelling of a chord's quality (`ma7`, `Δ7`, `m7(♭5)`, `6/9`, `sus`, `2`) into its notes, a lookup that shows only fingerings that sound the chord (a chord with none shows the largest simpler chord inside it, with a line saying so; a guitar slash chord with no fingering that has its bass lowest says, for each fingering, whether that shape plays the bass), and a piano keyboard worked out from the same notes; a sheet when a chord is tapped (a long press in stage mode), with a Guitar, Ukulele and Piano switch remembered on the device; with a capo, the shape played, and on the piano the chord as it sounds |
| SongView | The shared toolbar for song chart, practice song and stage mode: key picker, capo, lyrics only, metronome, Nashville, diagram strip, text size; applies the personal or team key (PRD 6.1 C). The metronome bar drives beat lights and auto-scroll from the click's beat callbacks. Also Fit, Columns, A− and A+, and the Notes switch |
| FitLayout | A custom SwiftUI `Layout` that places sections in one, two, or three columns and finds the largest text size at which the whole song fits. On wide displays, a third column is used only when every chord line fits one row (section 9) |
| SongNotes | Notes anchored to a section and line; private or shared; shown beside their line; hidden by one switch |
| PracticeAudio.Metronome | Lookahead scheduling on the audio clock, accents, count-in, tempo map per lineup, background audio |
| PracticeAudio.Tuner | Microphone input tap, YIN pitch detection, cents display |
| PracticeAudio.Player | Owned audio file, key change -12 to +12 semitones, tempo 50% to 150%, A-B loop (source 2) |
| Backend | `ChurchStore` methods over APIClient; session token handling; maps server errors to messages |
| SyncStore | Local tables, outbox, one-call change fetch from `/changes?since=`, conflict prompts |
| Stage | Full-screen lineup, idle timer off, page turns by swipe and keyboard, long press for a chord diagram, Focus filter |
| Feed | Posts and announcements, report, block, and a member's "Request a song" (a post whose words start with `[song request] `, read back as a song request card) |
| Admin | Owner-only screens for announcements, flags, config and church status |

---

## 6. Local store and sync

- **Kept on the device:** every lineup of the member's churches published in the last 14 days and the next 30 days, all songs those lineups use, the member's preferences, and the starter library.
- **Fetching:** a full refresh runs on launch, on returning to the app, on pull-to-refresh, Sync now, when a push arrives, on a group switch and every 5 minutes while the app is open. One call to `/changes?since=` returns every changed or deleted row since the last sync. There is no live connection, so the app uses no battery while idle (Inference).
- **Writes:** saved locally first, then sent from an outbox in order when online.
- **Conflicts:**
  - Small fields (ready marks, tempos, notes): last write wins.
  - Can't make it (PLS-289): a member's "Can't make it? Tell Anna" on a published date queues `cantMake(sunday)`; it is sent as the state it ended in (`PUT` told, `DELETE` taken back) and the mark is kept on the device (`SyncState.cantMake`). A refusal (the date is a draft or gone) drops the mark. A leader's full refresh reads the list into `SyncState.unavailable`, and the Schedule marks those people's parts "can't make it" and shows a count badge. The server's push to the leaders names the kind of date and the group, never the person.
  - Away dates (PLS-327): a person marks the days they can't serve from the Schedule's Away dates row, once for every group they are in. The list is the person's, not a group's, so it lives outside the outbox in `ChurchState.myAway`, tagged with the signed-in person's id; a change marks it unsent and the next round, light or full, sends the whole list with `PUT me/away`, which the server keeps as sent. A full refresh reads `GET me/away` unless a change is still unsent, so a change made on another phone shows here. A server without the route (404) keeps the list unsent until a full round finds it; any other refusal (such as more than 100 ranges) brings the server's copy back and Settings' sync line says why. Signing out clears the list. A range is two Gregorian day names (YYYY-MM-DD) read in the phone's time zone, so a time zone never moves one. A leader's full refresh reads the group's members' ranges that have not ended into `SyncState.away`; the Schedule shows an "N away" badge on a date and "Ruth is away" on her part, and the rota editor names who is away that day and marks their chips. A member sees only their own.
  - Chart text: the app sends the song with the version it started from. If the server answers that a newer version exists (409), the app shows "your version or theirs". Both are kept as revisions.
  - Versions (song page, Edit chart): a group song's Versions sheet reads `GET churches/{id}/songs/{songID}/revisions` (`SyncEngine.serverRevisions`) when it opens, so every save for everyone is listed on every device, numbered as the server numbers it, with the versions this device kept for a sync conflict that the server does not hold ("Kept from a sync conflict", `SongRevision.merged`), so an edit that lost a conflict stays restorable. A server version carries only the chart text, so Restore puts that chart into the editor and the song's title, key and tempo stay as they are. Until the list arrives, offline, or for a song that is not on the server (a typed or Just me song), the sheet lists the last ten versions kept on this device (`ChurchState.revisions`).
- **Past dates (Earlier list):** the phone keeps past dates and the server never drops them, but a phone that dropped some before they were kept does not get them again from `/changes`. So once per group (`SyncState.pastDatesRead`) a full refresh also reads `GET /churches/{id}/sundays` and keeps every date it does not hold, with its setlist and parts (`ChurchState.applyDateHistory`): a date with a change waiting in the outbox is not overwritten, and a removed date stays removed. `ChurchStore.earlierDates` lists dates before today for Lineup's Earlier list and Schedule; a past date's page is read-only. Later rounds are unchanged.
- **Stage mode** reads only the local store, so Wi-Fi never matters on Sunday.
- **As built (piece 6, `ios/PraiseLineup/Sync`):**
  - The outbox holds markers that name a thing (a song, a Sunday's lineup, a ready mark), not request bodies; the body is built from the store when sent, so repeated edits coalesce. Pending local changes win over pulled rows.
  - Two kinds of round (cost plan PLSB-8, piece 2). A light round sends the queue, then makes one `/changes` call and nothing else; it runs every 30 seconds while the app is open (so a ready mark reaches the leader within a minute) and 1.5 seconds after a change is queued, so an edit still goes up within 1.5 seconds. A full refresh is a light round plus the members, the groups list and the other groups' dates, `/starter-songs`, the team feed and `/blocks`; for a leader it also reads `GET sundays/{id}/unavailable` for each of the next eight published dates, so the Schedule can mark who cannot make it (PLS-289), and `GET churches/{id}/reports` into `SyncState.reports` for the review list on Members (PLS-352); every full refresh also reads this person's away dates and, for a leader, `GET churches/{id}/away` (PLS-327); the first full refresh of each group also reads `GET churches/{id}/sundays` for its past dates (Past dates above). It runs on launch, on returning, on pull-to-refresh, Sync now, a push (while the app is open or when tapped, piece 7), a group switch, and as the loop's round once 5 minutes have passed since the last one. A muted kind sends no push, so its feed waits up to 5 minutes.
  - `/changes` lags 2 seconds, so rows can arrive twice and merging is idempotent. The app reads `/starter-songs`, the team feed and `/blocks` on each full refresh.
  - The server's starter library is empty, so a bundled hymn becomes a church song the first time a lineup uses it; one of the eight retired starter songs (PLS-445) becomes an ordinary, listed church song the same way. The Sunday link is kept in the server's `notes`. A song's reference links (Spotify, Apple Music, YouTube; `Domain/ReferenceLink.swift`) are set per lineup song in the setlist editor and ride as the last lines of that lineup song's server `notes`, one address per line; the app splits them back out on a pull. They open from the setlist rows and the song page's Listen sheet.
  - Offline or a 5xx keeps the queue; a 401 signs out and a 426 (too old) keeps the queue; other 4xx drops that change and Settings shows the refusal.
  - A new song's first save carries `clientID`, a key of its own kept until the server answers, because the request can reach the server after the app's 20-second timeout. The server answers a repeated key with the song it stored. If that copy is older than the song on the phone, the phone's words go as an ordinary `PUT`.
  - A new Sunday's first save carries a `clientID` the same way. The server answers a repeated key with the Sunday it stored. If that copy's link or script note is older than the phone's, they go as an ordinary `PATCH`.
  - A date's setlist goes as `PUT sundays/{id}/songs`. A save that changes a published setlist makes it a draft on the server until a leader publishes again, as it already is on the phone (PLS-374; the server's side is the backend's TECH-SPEC section 3i). While the phone still holds the date as published, the save carries `keepPublished: true`: every edit that makes a setlist a draft has already done so on the phone, so what is left is a tweak, a tempo or key a leader saves for the team from a chart or songs moved by a removed set, and the server keeps the date published. The app sends no second publish for a tweak.
  - A member's Save for team on a chart opened from This Sunday changes their own copy of the setlist, for their chart and stage view, and sends only the lineup song's tempo, `PUT sundays/{id}/songs/{lineupSongID}/tempo`, which the server takes from a leader or anyone on the date's team. The date and setlist saves are a leader's, and the server refuses them from a member (PLS-484).
  - On a chart opened from the Library, Save for team changes the song's own tempo, which goes as the song's save, `PUT churches/{id}/songs/{songID}`, and the server takes that from a leader only. So the drum panel there offers it only to a leader, a Just me player and anyone on a song of their own (`ChurchStore.maySaveTeamTempo`). A member's changed tempo there stays their practice tempo, which travels with their song preferences and is still there after the next copy of the song from the server (PLS-485).
  - Drawn notes (ink) go as song notes, one note a layer (section 9 item 11). Not synced: typed song notes (no app screen yet) and auto-scroll (device only). A person's chord marks (section 9 item 12) and the chords they added over words of their own chart (PLS-171) travel with their song preferences, as `chordMarks` and `addedChords` on the prefs body, which the server keeps on the person's own prefs row, so they follow them to their other devices and never to anyone else's. Past Sundays are not shown while synced.
- **Backend version:** the app sends its version (`CFBundleShortVersionString`) in `X-App-Version` on every request. When the server's `MIN_APP_VERSION` is newer, it answers `426` with `{reason, minimumAppVersion}`. The sync status then reads "Update the app" (Settings) with a banner on the Sunday screen, not "offline". Queued changes stay in the outbox and go up once the app is updated.
- **Slow first request:** after idle time the server takes a few seconds to wake (backend spec section 3). The app shows its stored data at once and syncs in the background.

---

## 7. Sign-in and accounts

- Sign in with Apple through AuthenticationServices. The app sends Apple's identity token, a random nonce (Apple gets its SHA-256 hex) and the authorization code to `POST /auth/apple`; the server checks the nonce, keeps a token from the code to revoke on account deletion, verifies the token and returns its own session token, kept in the Keychain.
- Sign in with Google (PLS-172), with no Google SDK: `GoogleSignIn` opens Google's page (`accounts.google.com/o/oauth2/v2/auth`) in SwiftUI's web sign-in sheet for the app's iOS client, asking for `openid profile` only, with PKCE (S256) in place of a client secret and the SHA-256 hex of a random nonce, as for Apple. Google sends the person back to the client id written backwards (`com.googleusercontent.apps.<id>:/oauthredirect`); the app trades the code at `oauth2.googleapis.com/token` and sends Google's ID token and the nonce string to `POST /auth/google`, which checks the token for the iOS client id and returns a session token like Apple's. The server keeps no Google token and no email address; the name comes from the token. An Apple sign-in and a Google sign-in are separate accounts until linked in Settings (PLS-265). The iOS client id is kept in Infisical (`GOOGLE_IOS_CLIENT_ID`, dev) and written into the git-ignored `ios/Config/Google.local.xcconfig` by `ios/Tools/write_google_config.sh`; a build without it offers Apple alone.
- Every place that signs in (Welcome, Join, Create a church, Start your band, Restore purchase and the Plus sheet) opens one sign-in sheet (`SignInSheet.swift`): Sign in with Apple first, Sign in with Google under it, each in its company's own look, and a note that the two are separate until linked in Settings. The device remembers which one it used (`AccountSnapshot.signedInWith`), and Settings says it under Sign out. Settings › Sign-ins lets a person link their other sign-in so both open the same account and library; the server responds 409 if a sign-in already opens another account, and the app tells the person so. Delete my account for a Google sign-in says that Google lists the app in the person's Google account until they remove it there.
- Email one-time codes come with Android (backend spec section 9). Apple and Google are enough for iPhone and iPad.
- Onboarding: create a church or join with a link or 6-character code; confirm age 16 or older (PRD Q6). From piece 1, How will you play? offers Just me with no sign-in, a band, a church team, or join; only starting or joining a group (or buying Plus) signs in and asks the age (section 22).
- Sign out and Delete my account each ask what stays: keep songs (own songs, setlist and settings stay; every group's songs, dates and feed leave) or erase (clears the local store and the Keychain, App Store rule 5.1.1(v), source 6). Delete also calls `DELETE /me` to remove the person and revoke their Apple sign-in on the server (source 6). Sign out tells the server to end the session with `DELETE me/session` (the session runs out on its own offline). Just me players with nobody signed in have Start over, which erases the device and shows Welcome again.

---

## 8. Audio

**Metronome**

- An AVAudioEngine graph with a player node fed pre-rendered click buffers, scheduled ahead on the audio clock, not on timers.
- Accent patterns per time signature; count-in of 1 or 2 bars; a tempo map that follows the lineup order.
- **Sounds:** a Sound choice kept on each phone (not synced): the new click (the default), a drum beat (kick, snare, hi-hat) or a soft drum beat (kick, side stick, shaker), with a volume slider beside it. Every sound is made in code (`DrumKit`), so nothing is licensed or shipped as audio. The drum beats play eighth notes in 2/4, 3/4 and 4/4 and count in with drumsticks; they ignore a song's subdivision and feel lines. The drummer's stage panel always plays the click.
- **Counting 6/8:** the tempo counts the dotted quarter, two big beats a bar each split into three eighth notes; the beat lights stay six, with 1 and 4 drawn larger.
- **Voices:** one player node plays one buffer at a time (a later hit replaces a ringing one), so each voice has its own pair of nodes, started together at one host time; the offline test compares the rendered mix with the hits added up at their scheduled samples.
- The background audio mode keeps it running when locked. Worship Drummer plans the same behaviour (source 7).
- **On every song screen** (PRD 6.1 C): one shared metronome service plays while the chart stays on screen. It posts each beat's audio time to the UI, which flashes the beat lights on the display frame nearest that time, so the lights match the sound, not a timer (Inference).
- **Practice tempo:** a personal tempo per song, stored in the member's song preferences; the lineup's tempo stays the team's.
- **Auto-scroll:** while the click plays, the chart scrolls at the member's speed for that song (lines per minute), paused by a tap (the Auto-scroll pill then shows off, and pressing it follows again). It does not need to know where each chord falls. **Chart follow (PLS-400):** `ChartFollow` is the one value that decides whether the chart moves while the click plays (modes still, counting in, by chord, by time, held, off), from the click, the pill, a drag, a tap, a page swipe, drawing, the click's clock and the lit chord. A gap of more than half a second between clock ticks counts as no time passed, so the chart does not jump when the pill comes back on.
- **Chord lights on the beat (PRD 6.3, Q16; built):** beats per chord are entered once in the song editor ("Beats per chord", a menu on each chord of each chart line) and saved in the chart as `{x_beats: 4 2 2}` under the line, one number per chord in order (`ChartLineModel.beats`; ChordPro leaves `x_` directives to the app, so other apps skip it). A line whose beats no longer match its chords (a chord added or removed since) is ignored and plays a bar a chord. Bar rows ("| C / / / |") need nothing entered: their held beats are the beats, and a bar with fewer slots than beats shares the bar between its chords, the last taking what is left. `ChordTimeline` lays the chart's chords out in song order (repeats keep their time; a song with no beats and no bar row has no timeline, so nothing lights). While the click plays, the song page reads `MetronomeEngine.songBeat(for:)` (the audio clock's step, less the count-in, in beat lights) about 30 times a second, lights the chord sounding on the chart (`PLChordChart.lit`, an accent pill; VoiceOver reads "playing now") and follows it: a scrolling chart scrolls its line into the top part of the page, a paged chart turns to its page. The time-based auto-scroll leaves such a song alone; the Auto-scroll pill switches this chord follow on and off, and a finger on the chart, drawing, a tap, or a swipe to another page holds it (a swipe until the chord reaches the page shown). A drummer has no pill: the chart always follows the chords, and a tap does not hold it. Stage mode and the backing band (which will read the same beats) are not wired yet. **Click owner (PLS-374):** a running click names its owner (`ClickOwner`: Tools, a song page, or stage mode, none carrying a song because the live song changes under them; `ClickState.after(_:)` is the one function every start and every screen's stop goes through), and each screen shows, follows and stops only its own click through `isPlaying(for:)` and `songBeat(for:)`. A click started in Tools stops when you leave Tools, as the song page's click does when you leave the page.

**Tuner**

- Microphone input tap at 44.1 or 48 kHz, YIN pitch detection on 2,048-sample windows, measured against the string (Tighten or Loosen).
- Asks for microphone permission only when the tuner first opens.

**Key detection**

- Analyzes a song's recording or microphone input against the chord chart in all 12 keys to find the most likely key (`KeyFinder`). The user taps "Find it from a recording" in the song editor, which listens through the microphone or reads an audio file from the Files app.
- FFT analysis with a 2,048-sample hop (Decibel scale, overlapped windows) computes energy in each semitone band for the chart's chords across a 5-second window. Matches the chart transposed to each of the 12 keys against the recording's energy profile. Returns the three best-scoring keys with their confidence scores.
- Shows a sheet (`KeyDetectionSheet`) with the three results; the user taps one to confirm or dismisses the sheet to keep the original key. Nothing is saved until confirmed.
- Audio files are imported from the Files app (MP3, M4A, WAV, AIFF), copied into the app's private storage. Microphone input works at 44.1 or 48 kHz.
- Asks for microphone permission only when the user taps Listen (the first time key detection is used). A cancelled or denied permission shows a file picker fallback.
- Tests render chord progressions as stacked harmonics, so the suite can check detection accuracy without shipping audio files (`KeyFinderTests`).

**Own-audio player**

- Imports from the Files app (MP3, M4A, WAV, AIFF), copied into the app's private storage and never uploaded.
- Signal path: AVAudioPlayerNode, then AVAudioUnitTimePitch (pitch -1,200 to +1,200 cents; rate 0.5 to 1.5), then the main mixer (source 2).
- A-B loop by sample frame.
- Apple Music and Spotify tracks cannot be used (DRM; no audio access, sources 8 and 9).
- Listen (Spotify): the song page's Listen sheet opens the song in the Spotify app. A Spotify account the person connects in Settings (PKCE, no client secret; tokens in the Keychain marked this device only; nothing reaches the server) plays a recording the person picked from a title search (up to 10 results, remembered per song on the device) through the Spotify iOS SDK's App Remote, with a strip above the dock and a play control in stage mode. The client id is `SPOTIFY_CLIENT_ID` in Infisical (dev), written to the git-ignored `ios/Config/Spotify.local.xcconfig` by `ios/Tools/write_spotify_config.sh`; a build without it offers Open in Spotify only. Spotify's development mode allows five accounts and Premium; `-plState spotify=demo` shows the strip without Spotify.
- Listen (Apple Music): anyone who has not connected Spotify gets Apple Music behind the same Listen sheet, strip and stage control, through MusicKit (`AppleMusicPlayback`, `Listen/AppleMusicPlayback.swift`). Apple's permission sheet asks only when the person taps Allow Apple Music, makes a setlist's playlist or opens New releases (`NSAppleMusicUsageDescription`); without a subscription Apple's own offer shows and Open in Spotify stays. Search is `MusicCatalogSearchRequest` (10 results), the pick is remembered per song on the device, one per service, and the player is `ApplicationMusicPlayer`. No key or secret of ours is involved: the MusicKit service must be ticked on the app's App ID in Apple's developer portal. MusicKit does not play in the simulator; `-plState appleMusic=demo` shows the strip without it.
- Setlist to an Apple Music playlist (PLS-333; `Listen/SetlistPlaylist.swift`, `Listen/SetlistPlaylistSheet.swift`): Make Apple Music playlist under a date's setlist, on This Sunday and on the date page, opens a sheet that makes the playlist at once. `SetlistPlaylistMaker` takes each song in `Lineup.ordered(bySets:)` order from the first Apple Music song link among its reference links (one `MusicCatalogResourceRequest` for all of them; a song page or an album page's `?i=` track), else the person's Listen pick for Apple Music, else the best `MusicCatalogSearchRequest` result for its title (the first whose title, without a bracketed part or what follows " - ", is the song's, else Apple's first). It saves with `MusicLibrary.createPlaylist` and keeps the playlist's id per date on the device (`RememberedPlaylists`), so a second tap replaces that playlist's songs with `MusicLibrary.edit` instead of making another; a playlist the person deleted is made again. When no song is found no playlist is made. The library side is the `AppleMusicLibrary` protocol, with a stand-in in tests and under `-plState appleMusic=demo`; `appleLink=well` gives that This Sunday song a leader's Apple Music link. Saving needs the subscription and Sync Library on; the usage string says the app saves a setlist as a playlist when asked.
- New releases from the group's artists (`Listen/ArtistReleases.swift`, `Listen/NewReleasesSheet.swift`; what the person sees is in PRD 6.3): `ArtistReleases.artists(in:)` reads the artists from the non-starter songs' artist lines, split on commas, ";" and "feat." so a band's "&" stays. `NewReleasesLoader` asks the `AppleMusicReleases` protocol about each artist by its whole name, then, when that finds nothing, by each piece of a joint credit of two or more words. The MusicKit side is a `MusicCatalogSearchRequest` for artists (5 results), keeps only the one whose name is the same, and reads its `latestRelease`, `fullAlbums` and `singles`, paging up to three batches while they still reach into the last 90 days; `ArtistReleases.recent` keeps those days, newest first, and drops a single that shares an album's title. Only artist names are sent and no subscription is needed. `-plState appleMusic=demo` gives a stand-in catalog, and `artistSong=1` adds a song with two named writers.

**Pad (stage mode)**

- Stage mode's top bar has a Pad button. It is off until the person taps it, then plays a soft pad in the key the stage shows for each song: the person's own key for the song, else the song's. A second tap, or leaving stage mode, fades it out over 3 seconds.
- Made on the device (`PadSound`), so nothing is recorded, licensed or downloaded: sine partials of the key's root, its fifth and its octaves, with no third, so one pad sits under a song in the major key and one in the minor key. The root lies from G2 to F♯3. Each voice is tuned a fraction of a hertz apart in the left and right channels and swells slowly; every partial and swell turns a whole number of times in the 12-second loop, so the loop plays on without a click.
- Each key loops on an AVAudioPlayerNode of its own, three at most. A song in another key fades across over 4 seconds on an equal-power curve (`PadMix`), so the two keys overlap with no gap; a song in the same key plays on. A key's first loop is made off the main thread while the key sounding now holds; the last three keys' loops are kept.
- The click, the pad and the Play along recording share the audio session (`PlaybackSession`, state `inactive`, `playing` or `listening`): each claims it while it sounds, and it is let go only when the last is done, because letting it go stops every running engine. Other apps' audio mixes in only while every holder allows it (the click and the pad do, the recording does not). The tuner and the key finder hold it while they listen; a listen that ends under a holder still playing gives the playback category back instead of letting the session go. Interruptions by calls and routes are not part of this state (unverified on a device).

**v1.1 backing band (design ahead)**

- AVAudioSequencer with AVAudioUnitSampler instruments (bass, kit; the pad above ships first, on its own), driven by ChordKit's chord timeline and a small library of worship style patterns.
- Estimate: 8 to 12 focused weeks (Inference).

---

## 9. Chord engine (new)

1. Write the test cases first, from music theory and real charts:
   - all 12 keys, with sharps or flats chosen by the key;
   - slash chords, F sharp and G flat, D flat;
   - capo shapes and Nashville numbers;
   - section and repeat expansion.
   - The old web app's test list may be read as a checklist of cases. No code is copied.
2. Write `ChordKit` until every case passes.
3. View settings come from the member's own preferences: a personal key on library songs, a personal key override on lineup songs (shown with a "Not the team key" badge), capo, lyrics only and text size. They are stored on the server so they follow the member to the iPad, and never change the shared song or lineup.
4. Each chord is a tappable element that knows its spelled name and, with a capo, its shape name, so the diagram sheet looks up the right fingering.
5. Credits directives: `{title}`, `{artist}`, `{composer}`, `{lyricist}`, `{copyright}`, `{ccli}`. Import maps them to song fields instead of dropping them; the SongSelect PDF reader writes them from the sheet's header and footer (section 15). `{tag: ...}` lines are the song's tags, once each and in order (PRD "Song tags", `Domain/SongTags.swift`).
   - Key directives beside them: `{key}` is the chart's written key, `{original_key}` the recording's, and one `{x_singer_key: Anna Visser: G}` line per singer holds the key that person leads the song in (PLS-328, `SingerKey` in `ChordKit/ChordPro.swift`). ChordPro leaves `x_` directives to the app that wrote them, so other apps skip them; in the chart they reach every device of the group with the song, and the server stores them unchanged. The song editor shows them as fields and writes them back above the chart.
6. **Fit to one screen** (PRD 6.1 C): the song is laid out as whole sections. FitLayout measures each section at a candidate text size, tries up to three columns on wide displays (using the third only where every chord line fits one row), and binary-searches the largest size at which every section fits in the visible area, never below the person's smallest size. The search starts at 30 pt, or on an iPhone at 18 pt (`ChartFitter.iphoneFitLimit`, passed as `largest` by the song page; stage mode and iPad keep 30), clamped up to the smallest size. Sections stay whole unless one is taller than a column. Repeats render once, then as a one-line reference. Lyrics only, hidden notes, rotation and a size change rerun the fit. If nothing fits at the smallest size, the layout falls back to pages.
7. **Text size:** A− and A+ step the size and turn Fit off for that song; both are stored in the member's song preferences.
8. **Appearance:** Automatic, Light or Dark through `preferredColorScheme`, stored on the device, with a separate choice for stage mode. Light mode also takes one of the light themes (`DesignTokens.lightThemes`, picked in Settings; `design-system/README.md` "Light themes"). The theme also sets the app icon (`--theme-icon` in `themes.css`, `PLLightThemeToken.appIcon`): `AppIcon` is the main icon, the others are alternate icons set through `setAlternateIconName` when a theme is picked. Chords, lyrics and notes use colours checked for contrast in both.
9. **Song notes:** stored apart from the ChordPro text, anchored by section index and line index, so editing the chart never edits a note. If a chart edit removes the line, the note moves to the start of its section. Private notes sync only to their author's devices. **Typed notes (Domain/LineNotes.swift, Screens/Song/LineNoteSheet.swift):** tapping a line or a section's heading on the song page opens a sheet to type one note for that place (a heading takes the tap across its column and in the gaps over and under it, as its words are only a text size tall; `LineNote`, section counted before repeats are folded, `line` -1 for the heading; one note per place and person, at most 300 characters; a heading that shows its own note and one moved there opens both in one field, and Save keeps one note there, staying off while the text is over the limit). The notes are laid onto the chart as note chips after the repeats are folded (`ChurchStore.withLineNotes`), after a `{comment}` already on that line, so the fit counts them as it counts a comment; the Show notes switch hides them with the comments and stops the tap. A note on a group's song goes up as a song note (`OutboxOp.lineNote`, `SyncEngine.sendLineNotes`): body is the text, with `sectionIndex` and `lineIndex` (the server cannot change either afterwards, nor the lineup song it names); a note whose body is not a drawing is a typed note. A leader who opened the song from a date can switch on **Share with the team** in the sheet, which patches `shared` or, if the note names no lineup song yet, makes the note again naming it; teammates keep a shared note under `sharedLineNotes` with the author's first name, and a tombstone takes it away. Stage mode shows the notes too. Notes on a song the server does not have stay on the device.
10. Fixtures live in `Packages/ChordKit/Tests/Fixtures/` as ChordPro input and expected output.
11. **Drawn notes (ink, PRD "Drawn notes"):** a PencilKit canvas over the chart (`Screens/Song/InkCanvas.swift`), with Apple's tool picker while Draw is on. The chart is not a fixed page, so a stroke is kept at the chord-and-syllable piece nearest its middle (`Domain/Ink.swift`: section after repeats are folded, line in the song's section, segment of the line), with its path in text sizes from that piece's top left corner; `PLChordChart` reports every piece's frame through a preference and the canvas composes the ink at each fit, so a stroke follows its word through a new text size, columns, rotation or page. A section the fit splits over two columns keeps its line numbers (`ChartSectionModel.origin`, `lineOffset`). A piece that is gone sends its ink to the start of its section. Ink belongs to the key, capo and view (chords or lyrics only) it was drawn in and is hidden in any other, with a badge back; stage mode shows it and lets every touch through. Kept in `church.json` under `ink`, by song id. **Sync (PLS-110):** on a song the server has, each layer goes up as one song note (`OutboxOp.ink(songID)`, `Sync/SyncEngine.swift` `sendInk`; body `{"ink": {key, capo, lyricsOnly, groups}}` with the drawings as base64, under the server's 512 KB), made once, patched on each change and deleted when erased to nothing; the song's notes are read once before a note is made, so a first send the phone gave up on is taken over rather than made twice. A layer erased before its note id is known is kept, empty, until a send has looked for this person's note in that key, capo and view and deleted it, so a first post in flight or given up on cannot come back on the next pull (PLS-422). `/changes` brings this person's notes back on their other devices (a send still queued wins) and its tombstones take them away. A note made while the song is on this Sunday's lineup names its lineup song, and only such a note can be shared, so sharing a drawing whose note names none deletes that note and makes it again on the lineup song. A leader's **Share drawing with the team** switch (Display sheet, on a song opened from This Sunday, once the lineup is on the server) patches `shared`; teammates get the note in `/changes`, keep it under `sharedInk` with the author's name, and see it read-only on a second canvas under their own ink, in the key, capo and view it was drawn in, with a badge naming who drew it; stage mode shows it too, and the leader's page says "Shared with the team". Unsharing, erasing or taking the song off the lineup sends them a tombstone. The ink stays on the device without a group, on a bundled hymn the server has not heard of (it goes up once a lineup saves the hymn and the song takes the server's id), and on a Plus owner's own songs, since `PUT plus/songs` carries a song's chart and not its drawings (a follow-up). Pencil draws with Draw off (`drawingPolicy` pencil only and a hit test that lets fingers through to the chart); a finger needs Draw on. **Undo, Redo and Clear (PLS-461):** the app keeps its own steps (`Domain/InkSteps.swift`, `ChurchStore.inkSteps`, at most 50, not saved, never sent) rather than Apple's undo, which a relayout on turning the phone forgets; each step goes through `setInk`, so it syncs as any other change. The steps end when the song page closes, the key, capo or view changes, or the drawing changes from elsewhere. A step keeps the layer's current Share setting, and shares it again only when it brings back a shared layer that had left the store (Clear, then Undo).
13. **Delete or archive a song (PLS-277, PRD 6.1 B):** from Library or the song page, a leader can delete a group song and anyone can delete their own. A song a date's lineup or the Just me setlist uses is archived instead: the app hides it from the library but the setlist keeps playing it. Deleting an own song frees a place under the 30 free songs and, with Plus, syncs to the other devices so it never comes back. `Domain/ChurchStore+JustMe.swift` holds `removeSong(_)`, which answers whether the song was archived. **Sync:** own songs that this device deleted are stored in `ChurchState.deletedOwnSongs` with the time, and sent in `ownSongsForSync()` as `OwnSongDTO` rows with `deleted: true`; a song the server still has comes back only if this device deleted it later (`mergeOwnSongs`). A group song's deletion goes through `OutboxOp.removeSong(id)` (`Sync/SyncEngine.swift` `sendRemoveSong`). The app tries to delete it with `DELETE /churches/{id}/songs/{id}`; if the server answers 409 (in a lineup), the app archives it instead with `PUT` and `archived: true`, so it leaves the library and the lineup keeps playing it.

---

## 10. Stage mode, Focus and pedals

- `UIApplication.isIdleTimerDisabled = true` while the app is on screen, stage mode included, so the screen never locks while someone plays; auto-lock returns once the app goes to the background.
- Page turns: swipe, tap zones, and hardware keys through SwiftUI key handling. Bluetooth page turners send arrow or page keys.
- Leaving stage mode takes a deliberate gesture, so a bumped screen never exits (PRD section 7.3).
- **One run (`StageRun`, `Screens/Stage/StageSession.swift`):** a run pins its date and songs when it starts; a request while one plays is refused. A request that finds no songs to play (an empty lineup or setlist, from any button, the Shortcut or the widget) is refused too, and an alert, "No songs to play yet", says why (`RootView.startStage`). Lineup's This week card plays that card's date, not This Sunday's. When the lineup changes under it (a sync, a leader's edit), the run follows at once and the song on screen stays on screen wherever the lineup moved it (a song in the lineup twice keeps the copy nearest its old place), with its page, click and recording; a song that is gone gives way to the one now at that place. A lineup left empty keeps the pinned songs, and only the hold exits.
- **Follow the leader (PLS-304, PRD 6.3; `Screens/Stage/LeaderFollow.swift`):** on a published date of a group, a run gets a `LeaderFollow`. A leader's phone sends each song and page it turns to (`PUT churches/{id}/sundays/{id}/live`, body `{songID, index, page}`; one position kept, newest wins; `DELETE` when the run ends, after any send already on its way), one send at a time, retrying while offline. Every other member's phone asks `GET` on that route every 2 seconds and moves its `StageSession` (`jump`) to the same song (the copy nearest `index` when the lineup differs) and page (trimmed to this phone's last page: another phone fits its pages by its own text size and part). A position whose `updatedAt` is over 4 hours old is ignored. A teammate who turns a page or song themselves (`StageSession.moves`) steps out until they tap Rejoin the leader. Pills in the top bar (Leading the team, Following the leader, Rejoin the leader) take Offline ready's place, so the bar never wraps and moves the chart, and show only once the server has answered, and a teammate's go again once the server holds no fresh position (the leader ended the set), so with no network, no route (404) or no leader stage mode is exactly as before. Just me, drafts and dates the server does not know have no follow. The route is the backend's (backend PR #138; songID is 1 to 64 characters, index and page 0 to 999; a leader on a date never published gets 409, a member 404): a server that has not deployed it answers 404 and nothing follows. Several leaders in stage mode at once overwrite each other: the last turn wins.
- **Focus filter:** a `SetFocusFilterIntent` named "Stage" (named "Worship" until PRD round 10). When the person's Stage Focus is on, the app opens to stage mode and hides feed badges; the Focus state is persisted and automatically expires after 12 hours to prevent indefinite persistence if the app crashes or the Focus fails to turn off. Apps cannot turn a Focus on (source 4).
- **One-time guided setup:** a screen walks the person through a Shortcuts personal automation, "When PraiseLineup is opened, set the Stage Focus on" (Inference: uses the standard Shortcuts app trigger and Set Focus action).
- **Shortcut:** an App Intent, `OpenStageIntent` ("Open stage mode"), is also an App Shortcut, so it shows in Shortcuts, Spotlight, Siri and the Action button with no setup. It opens the app and asks for stage mode; stage mode plays the same songs as the Stage button on This Sunday (the church's lineup, or a Just me player's setlist) and needs no network. A person still on first run has no songs, so the request ends there.
- **This Sunday widget:** the `PraiseLineupWidget` extension (small and medium) shows the date and the lineup's songs with their keys. It reads one file, `this-sunday.json`, in the app group `group.com.rojcarranza.praiselineup`, which the app rewrites whenever This Sunday changes (`ThisSundaySnapshot`, shared by both targets) and then asks WidgetKit to reload. The widget has no sign-in and no network. A tap opens `praiselineup://stage`, which asks for stage mode like the Shortcut. A member sees the songs only once the leader has published the lineup.
- **Live Activity:** `StageActivity` (app) starts the "now and next" Live Activity when stage mode opens, updates it on each song change and ends it when stage mode closes; `StageActivityAttributes` (shared by both targets) holds its state, and `StageActivityWidget` in the `PraiseLineupWidget` extension draws it on the Lock Screen and in the Dynamic Island. Updates run one after another, so the Lock Screen ends on the song stage mode shows, and launch ends any activity a stopped app left behind. It needs no network and does nothing when Live Activities are off for the app.

---

## 10a. Languages

English and Dutch. `ios/PraiseLineup/Localizable.xcstrings` holds the app's words and `InfoPlist.xcstrings` the permission texts; the widget has its own pair. SwiftUI looks up literal text in the catalog by itself. Words the app passes around as a `String` are either made with `String(localized:)` or handed to a design-system component, which looks the text up with `plLocalizedString`; a name or song title has no entry and shows as it is. Counts use the catalog's plural variations ("%lld songs"), never an "s" glued on in code. English dates keep the British form (`Service.displayLocale`); another language reads dates in the phone's own language. Songs, chord names, section labels and what people typed are never translated. A translation names only the arguments its English source hands over, and numbers them (`%1$@`) to use one twice or in another order; `TranslationArgumentsTests` reads the shipped tables and fails on one that names more. To add a language, add it in the catalog and to `knownRegions`.

**Switching language (PLS-325).** The app has no switch of its own: Apple offers none, and a picker inside the app would leave the permission prompts, the widget and the notifications in the phone's language. Settings has a **Language** row, in its own group after Appearance, that shows the language in use (`AppLanguage.currentName`, "English" or "Nederlands") and opens iOS Settings at PraiseLineup's page through `UIApplication.openSettingsURLString`, where iOS keeps the per-app Language choice and restarts the app in it. `Info.plist` carries `UIPrefersShowingLanguageSettings = YES`, which keeps that choice on the page for a phone with one preferred language (unverified on a real phone: the key is known from a developer forum answer, not from Apple's documentation; and that the link lands on PraiseLineup's own page rather than Settings' first page is unverified on a real iPhone, the simulator opened the first page). `SettingsRowsUITests.testTheLanguageRowOpensIOSSettings` owns the row.

**Every word has Dutch.** `ios/Tools/test_dutch_words.py` runs in the gate and fails when (1) a catalog entry with words has no translated Dutch (the app's, the widget's and the App Shortcuts' catalogs), or (2) a text the Swift code hands to a view, a button, an alert or a design-system component, or a word chosen inside a sentence, is not a key of the catalog (`%@` or `%lld` stands for each value). A name, a song title or a sample person on its `ALLOWED_ENGLISH` list, and the owner admin page and the design-system gallery, stay English. A word that depends on the group's kind (church or band) is never glued into a sentence; each kind has its own whole sentence, so Dutch articles read right. `ios/PraiseLineup/AppShortcuts.xcstrings` holds the Dutch App Shortcut phrases.

**Notification texts.** The server's six pushes (backend `Sources/App/Push.swift`: new post, announcement or note; setlist published; someone can't make it; post reported; schedule changed; rota changed) are in the catalog with Dutch, one whole sentence per post kind and date kind, the group's name as the one argument (`NOTIFICATION_TEXTS` in the check lists them). The English sentence is the key, so a push that still arrives as plain text, or from a server that has not changed, reads English. The server sending them as `loc-key` and `loc-args` is the backend's second piece, started once this release is on phones; until then the server's own English words show.

## 11. Notifications and calendar

- **Push:** the app registers with APNs and sends its token to the server. The backend sends: lineup published, rota change, moved date, a reminder the day before a date, announcement, new post in my team, and a reported post to leaders. Each push makes the app fetch changes. Members mute each kind in Settings, except a reported post.
- **Calendar (EventKit):** when a member turns on "Add my services to Calendar", the app asks for calendar access and writes one event per service they are scheduled for, with the lineup name and their role. It updates or removes those events after a rota change. Updating needs full access; write-only access (iOS 17) may not read events back (Inference, check in R1).
- **As built (piece 7, `ios/PraiseLineup/Notifications`):**
  - Settings > Notifications asks for permission when the person taps Turn on, and mutes five kinds on the device: lineup published, rota changes, day-before reminders, announcements and team posts (every other post). The phone's token goes to `PUT /devices/{token}` with `environment` (sandbox in a debug build) and `muted`, again when the mutes change, and is removed with `DELETE` on sign-out. While the app is open a muted push shows no banner, and while stage mode plays no push shows a banner or makes a sound (`PushModel.holdsStage`); every push, muted or not, runs a sync round, and a tap opens Sunday or Team. The server's payload carries `kind`, `teamID` and, for a moved date, `sundayID` (`PushDestination`): a `moved` push (muted with rota changes) opens that date's own page, and a `report` push (never muted, sent to leaders) opens Members scrolled to the review list of reported posts. When the person is in several groups, the tap first opens the group that holds the date or the team, as a tap on Lineup or Groups does. A tap while stage mode plays waits until it closes, so a running set never moves to another group. `PushModel` answers the tap with the completion-handler form of the delegate method and calls the handler on the main thread: the async form called it from a background thread, and UIKit stopped the app as the tap brought it to the front.
  - The server sends `kind: lineup`, `kind: rota` and `kind: post` pushes, with the post kind in `postKind`. It keeps `muted` for each phone and sends that phone nothing of a muted kind, so a muted kind stays silent while the app is closed too (backend TECH-SPEC section 3d). The server sends through Apple with the key in Infisical (backend TECH-SPEC section 8), and `PushDeliveryUITests` proves a member receives each kind with the app closed, on request.
  - Day-before reminder (PLS-331): every evening at 18:00 in the server timer's time zone (Europe/Amsterdam), the server sends each person with a part on a published date that starts tomorrow one push, `kind: reminder`, when any of the date's songs is not marked Ready by them (backend TECH-SPEC section 3h). Its title names the date and the group ("Tomorrow's service in Sunday band") and its body only counts the songs ("2 songs not marked Ready yet"). The payload lists the songs by id in `songIDs`, in setlist order, and sets `mutable-content`, so no song title goes through Apple. The `PraiseLineupNotifications` extension, a notification service extension in the app group, rewrites the body with the titles ("Not marked Ready: Amazing Grace and Holy"). It reads them from `reminder-songs.json`, which the app rewrites whenever its songs change (`ReminderSongs`, shared by both targets, and `ReminderSongsFile`): the songs of every group on the server, open or parked, and nothing while signed out. A song the phone has no title for is counted ("and 1 more"); a phone that knows none of the songs shows the server's words. The words are English, like every push the server sends. Day-before reminders has its own switch, and a tap opens the date's page, as a moved date does.
  - Calendar: one event per upcoming service the person has a part in, titled `<team> · <parts>`, 90 minutes long, in the default calendar, with full access. Every group on the server is written, the open one and the parked ones (a parked group's services come from the dates sync keeps for it), so opening another group takes no events away. The events the app wrote are remembered on the device (service id to event id), changed in place after a rota change, removed when the part goes, and all removed when the switch is turned off. Only a church on the server is written: after Sign out, Delete my account or leaving a church the upcoming events are removed, and the sample schedule never reaches the calendar. Past services are left alone. When the person takes calendar access away in the Settings app, the switch shows Off with the reason and nothing is written; once access is back the app picks up where it stopped. A switch turned off without access keeps the written events and removes them once access returns (`CalendarLink`).

---

## 12. Feed moderation in the app

- A word filter before posting (`Domain/WordFilter.swift`, PLS-277): the New post sheet holds back a post or announcement with a filtered word (English and Dutch, whole words, look-alike symbols and stretched letters included) and shows a plain message that names no word. The server refusing one that slips past the app is a backend task.
- Report and block from each post's menu.
- The leader's review queue in Members and teams: every open report the server holds for the group (`GET churches/{id}/reports`, read on each full sync), one post a row. Keep resolves the post's reports (`PATCH reports/{id}` with `resolved`); Remove deletes the post and resolves them. A post stays in the leader's feed while it is under report; only the reporter stops seeing it.
- A contact address in Settings and on the App Store page (rule 1.2, source 6).
- Posts never expire (task PLS-7, the captain's answer: "No Pray button and no expiry anywhere"); the author or a leader removes one.

---

## 13. Owner admin screens

- **As built (PLS-288).** The owner is the account whose Apple user id equals the backend's `OWNER_APPLE_USER_ID` secret; `/me` carries no owner flag. The app learns it by asking `GET /admin/config` once at launch, on coming back and on sign-in (`AppStatusModel.refresh`): 200 means owner, 404 means not. The answer is kept per account in user defaults so Settings shows the row offline, and it only decides whether Settings shows **Owner admin**: the server checks again on every admin route.
- `Account/AppStatus.swift`: `AppStatusModel` reads `GET /app-status` (running announcements, maintenance message, oldest version served, global switches and the owner's per-group switches) and offers `isEnabled(_:in:)` for the features that will follow a switch. `OwnerAdminModel` calls the `/admin/...` routes.
- Banners: `AppStatusBanners` sits at the top of This Sunday, Practice and Lineup (PRD screen 6). An announcement shows from `startsAt` until `endsAt` and closes for good on a phone once dismissed; the maintenance message shows while the owner keeps it. The minimum app version is enforced by the server's 426 (section 12).
- `Screens/OwnerAdminScreen.swift` (screen 23): usage counts from `/admin/stats` (groups, active this week, people, published dates, blocked groups; practice sessions are not counted because the app sends none), announcements (post for 1, 7 or 30 days or until removed; remove), maintenance message and minimum version, feature switches (global, minimum version, per group by the owner's own groups or a pasted group id, delete) and blocking a group by id. The server lists no groups for the owner, so a group outside the owner's own needs its id.
- Tests: `AppStatusTests` (unit, canned server answers) and `OwnerAdminUITests` (a local server started with `OWNER_APPLE_USER_ID=test:<id>`, because the test sign-in stores `test:<id>`; run it with `TEST_RUNNER_PL_OWNER_ID=<id>` through `ios/Tools/with_local_server.sh`).

---

## 14. Analytics

- TelemetryDeck signals: screen opened, practice started, stage mode used, lineup published.
- Never song titles, post text, names or user ids.
- **As built (PLS-292).** `Analytics/Analytics.swift` posts to TelemetryDeck's HTTP intake with no SDK. `AnalyticsSignal` is a closed enum (`screenOpened` with a section name, `practiceStarted` for the metronome or play-along, `stageModeUsed`, `setlistPublished`), so a call site cannot add a title, text, name or id. The person is the SHA-256 of a random number made on the install. The app id comes from `PL_TELEMETRYDECK_APP_ID` (`ios/Config/TelemetryDeck.local.xcconfig`, from Infisical); without it nothing is sent. Tests and routed launches send nothing, and like diagnostics a signal leaves the phone only while a person is signed in (Just me keeps everything on the device, PRD section 10). The privacy label lists product interaction as collected for Analytics, not linked, not tracking.
- **Crash, hang, launch and disk-write reports (PLS-125 item 4, as built).** `Diagnostics/` subscribes to Apple's MetricKit, with no third-party kit. `DiagnosticsReport` keeps only crash, hang and disk-write diagnostics and launch and disk-write metrics from the JSON MetricKit gives, drops the person's region at any depth, and wraps them as `{kind, appVersion, payload}`. A report waits as a file in Application Support and goes to `POST /diagnostics` on the project's own server with no `Authorization` header, so it is anonymous. It leaves the phone only while a person is signed in (Just me keeps everything on the device, PRD section 10), in the background, and never blocks stage mode. The server must answer 2xx to keep it, or 400, 404, 413 or 422 to drop it; any other answer keeps it for the next launch or sign-in. `PrivacyInfo.xcprivacy` names Crash Data and Performance Data as collected for App Functionality, not linked to the person and not used for tracking; and Name, User ID and Other User Content as collected for App Functionality, linked to the person and not used for tracking (signed in only, the sign-in with Apple or Google account and the team's songs, setlists, dates, posts and notes). It declares required-reason APIs for user defaults, system boot time and file timestamps. See `docs/app-store/privacy-label.md` for the App Store privacy label, which must stay in step with `PrivacyInfo.xcprivacy`. The `/diagnostics` route on the backend stores each report and answers 202, as `praiselineup-backend` PR #32 describes.

---

## 15. Song file import (SongSelect PDF and ChordPro)

- **Add song › Import song files** takes SongSelect chord-sheet PDFs, ChordPro files or whole folders from the Files app (`Import/SongImport.swift`). Files are read where they are, inside their security scope; nothing is copied. A folder is read several files at once, one per processor core and at most eight, each file exactly as it reads on its own; the review lists them in the folder's order and the overlay counts them one at a time, in order.
- `Import/SongSelectPDF.swift` reads a SongSelect PDF's text layer with PDFKit: the title, writers and the `Key - E | Tempo - 125 | Time - 4/4` line from the header; sections, chords and lyrics from the body, in one or two columns, each chord placed over the syllable the sheet drew at the chord's left edge. Bar grids (lines with bar marks and chords on their beats) are recognized and stored as structured bar rows, so they render with one box per bar and wrap as boxes, not as runs of "/" and "|" chords. The copyright, the CCLI song number (`CCLI Song #` in English sheets, `CCLI Lied #` in Dutch ones) and the licence number from the footer end the song even when another document follows in the same file. A reading is complete with a title, a key and chords; the CCLI number and copyright are not required. A PDF without SongSelect's CCLI footer goes through the pasted-chart reader instead, and pictures of chord sheets (PDF or image files) are read by `Import/PictureSheet.swift` with Vision text recognition. Anything unreadable (no text, no chords) is named in the review and never saved.
- `Import/PictureSheet.swift` reads a chord sheet that is a picture (a picture-only PDF, a JPEG, PNG or HEIC file, a photo from Photos, or the pages of a camera scan) on the phone with Vision text recognition: every word keeps its box, small marks the first look left are read again (tiles, then a second look at unread ink, then lone letters matched to chords already read), and the chart is built with SongSelectPDF's own line kinds and chord placement. On a picture every run of a lyric line starts a new word, so a space goes between runs even where their boxes nearly touch, as the words of a tall observation do (a PDF's runs can be syllables of one word, so the PDF reader keeps touching runs together). The looks that need nothing from each other run at the same time (the whole page, its six tiles and the search for ink, then every unread cluster), and what each look adds is still decided in the order they once ran one after another, so a page reads exactly as it did then. At most four pictures are read at once in the whole app, however many pages or files are being read. Heading lines above the first section are dropped (the first is the title). The heading is the first page's top rows down to the first that names a section or holds chords in either column; on a two-column page they are read across the whole page before the body is split into columns, so a heading that runs past the column boundary, or carries the writers or tempo far to its right, keeps its words in the heading and none of them in a section. On a later page only a top row that is the title alone (with at most "(cont.)" or a page number) is dropped, so a page that starts mid-verse keeps its first line. The sheet's footer (the copyright line, the CCLI number and SongSelect's licence line) and everything below it in a column is dropped, never read as lyrics. The chords the reader was unsure of stay marked on the right chords in reading order, also on a row with a dash or bar marks (`PictureSheetRowWalkTests`). A section name read with a digit for a letter ("So1o 2") is still a section name. **Add song › Scan a chord sheet** opens Apple's document camera (`Screens/Library/DocumentScanner.swift`, VisionKit), which finds, flattens and straightens each page; the pages scanned together are read in order as one song, as a PDF's pages are, and the overlay counts them. The camera asks for permission on first use (`NSCameraUsageDescription`). The row shows only where the camera scan exists, so not on the simulator unless `-plScan` stands in. Nothing is uploaded or kept: only the chart text is saved. Every picture song opens on `PictureCheckScreen` (the picture beside the read chart, chords the reader was unsure of marked, Edit opens the song editor filled in) before the import review; nothing saves until Save. `PictureCheckWalk` keeps the walk's songs fixed as it starts, so "Check song n of m" counts every picture song; a song the editor saves is marked Saved in the review rather than In library, and Skip to review leaves the songs not yet checked in the review, saved with it (`PictureCheckWalkTests`). Measured on the two picture files of the Not SongSelect folder: the typed sheet reads 118 of 118 chords on a Mac and 116 of 118 in the simulator, none wrong, 11 sections; the handwritten photo 48 of 88 on a Mac and 19 in the simulator (the simulator's recogniser reads fewer handwritten chords).
- The review (`ImportReviewScreen`) lists one song per CCLI number: several keys of one song become one song in the first file's key, with the other keys named. Songs already in the library are marked and not saved again, so importing the same files twice adds nothing. Save adds the new songs to `ChurchStore` with the writers, copyright, CCLI song number and licence as credits.
- ChordPro files go through the ChordPro parser; the credits directives of section 9 become song fields and credits.
- The owner's church songs are its Worship Chords folder of SongSelect sheets (193 files and 140 songs when the import was built; the church keeps adding sheets), imported this way; nothing in Worship Lineup is read (PRD Q12), and the backend's `scripts/worship-lineup-import` is not needed for them.
- `SongImportTests` read that folder in place on the owner's Mac (`PL_WORSHIP_CHORDS` points elsewhere) and are skipped where it is absent. No song file, lyric or chart from it is committed (CCLI licence).

---

## 16. Testing

| Layer | What | When |
|---|---|---|
| ChordKit unit tests | Fixtures for all 12 keys, slash chords, capo, Nashville, arrangement | Every change |
| FitLayout | The starter hymns laid out on iPad and iPhone screen sizes: whole sections, never below the smallest size, up to three columns chosen when they fit at a larger size (the third only on wide displays where every chord line stays on one row) | Every change |
| Domain unit tests | Role rules, expiry, sync ordering | Every change |
| Chart editing | Tap edits against the ChordPro typing would write; marks applied, transposed, reconciled and synced (`ChordEditTests`); Edit chart on an iPhone (`ChartEditUITests`) | Every change |
| PracticeAudio | Click timing drift under 1 ms over 10 minutes (offline render test); time-pitch settings; beat callbacks match the rendered clicks; the tuner's and the key finder's microphone taps run on the engine's own audio thread (an offline render in place of the microphone) | Every change |
| Import | The church's SongSelect folder read in place on the owner's Mac (193 files when the import was built; the church adds more): every file except five named ones a complete chart with every chord on its syllable, one song per CCLI number, importing again adds none, unreadable files named, reading the folder several files at once gives what reading one at a time gives, counted in order; a ChordPro file keeps its credits | Every change on that Mac; skipped elsewhere |
| Timing | Code that waits or measures time (the sync loop's pauses and its 5-minute full refresh) takes an `AppClock`; tests hand it a `ManualClock` and move it, so none waits on real time. New tests are written in Swift Testing (`SyncTimingTests`); the XCTest suites stay as they are | Every change |
| Server answers | The backend's `SavedAnswersTests` run every route the app calls and save the real answer as `Tests/AppTests/Contract/<route>.json` (ids, dates and tokens replaced by fixed stand-ins); `ContractAnswersTests` decodes the copies in `ios/PraiseLineupTests/Contract` with the app's own types, so a renamed or retyped field fails a test. After the backend records new answers, `ios/Tools/sync_contract.sh` copies them here and `--check` shows drift | Every change |
| SyncStore | Outbox order, conflict prompt, offline reads, against the backend run locally with Postgres in Docker | Before each TestFlight |
| Data races | The app, unit-test and UI-test targets all build in Swift 6 language mode, so the compiler refuses a data race it can see. The unit tests' `SyncStub` route closures belong to the main actor, and the URL loading thread waits on the main actor to run each one. The nightly run adds `ios/Tools/tsan_unit_tests.sh`, the unit tests under the Thread Sanitizer, and the backend's `scripts/test-tsan.sh` | Every change (compiler); nightly (Thread Sanitizer) |
| UI tests | Stage mode with networking off; onboarding with an invite code | Before each TestFlight |
| Speed baselines | Launch time, peak memory in stage mode, and stage opening time (`PerformanceUITests`, five runs each) against `ios/Tools/speed_baseline.json` (allowed slowdowns: launch +25%, memory +15%, stage opening +30%); re-save the baseline after intentional performance changes | Nightly |
| Manual | Two accounts in one church; a Bluetooth pedal; a real Sunday at the owner's church | Each release |

---

## 17. CI and release

- Every pull request goes through the no-mistakes gate on the owner's Mac (`CLAUDE.md`), which runs the checks and unit tests before it pushes the branch. There is no Xcode Cloud; releases are archived in Xcode and uploaded from the same Mac (PLS-311 plan A).
- The app has a version and a build number, `upload.attempt` such as `0.2.0 (1.1)`, whose upload part rises with every upload and keeps counting across versions, a `CHANGELOG.md`, What's New text in English and Dutch, and release tags. `docs/RELEASING.md` has the steps; `ios/Tools/release.py` does them.
- The app talks to the backend through its own `APIClient` (`ios/PraiseLineup/Account/APIClient.swift`). There is no generated client or pinned package tag; the app and server stay compatible through additive-only server changes and the server's minimum app version (a `426` answer).
- Releases: TestFlight internal (the owner's church, on the live server), then external TestFlight (interview churches), then the App Store with a phased release.
- Feature switches ship code dark, then switch on per church.
- Versions, change log, TestFlight, submission, phased release and rollback are in [RELEASE.md](RELEASE.md) (the runbook) and `docs/RELEASING.md` (versions).

---

## 18. App work with effort

Focused weeks are about 40 hours each (Inference). Backend milestones B1 to B4 are in the backend spec; the PRD's release totals include both.

| Release | App work | App focused weeks | With backend |
|---|---|---|---|
| R1 Your church on TestFlight | Sync and offline store (2 to 3); ChordKit (2 to 3); library, editor, song file import (3 to 4); charts (1 to 2); fit to one screen, columns, text size and appearance (1 to 1.5); song notes (0.5 to 1); lineups, rota and calendar (2 to 3); stage mode (1 to 2); metronome on every song screen, with beat lights and auto-scroll (1.5 to 2.5) | 14 to 22 | 19 to 29 |
| R2 App Store | Onboarding polish (0.5 to 1); admin screens (0.5 to 1); analytics, privacy texts, App Review (1.5) | 2.5 to 3.5 | 3 to 4.5 |
| R3 Practice and feed | Tuner (1); own-audio player (1.5 to 2); ready marks (0.5); feed and moderation (1.5 to 2.5) | 4.5 to 6 | 5.5 to 8 |

---

## 19. Technical risks

1. **Long calendar time at 5 hours a week.** Mitigation: three releases; R1 replaces the web app for the owner's church first.
2. **App and backend drift apart.** Mitigation: additive-only server changes and the server's minimum app version (a `426` answer).
3. **Audio timing on older iPads.** Mitigation: buffer scheduling on the audio clock; test on the team's oldest iPad.
4. **Offline edits collide.** Mitigation: song versions, a 409 answer and revisions.
5. **Slow first request after idle time.** Mitigation: stored data shows at once; sync runs in the background.

---

## 20. Project constraints

- Read `docs/PRD.md` and `docs/TECH-SPEC.md` first. They are the source of truth for scope.
- The backend lives in `praiselineup-backend`. Never write SQL or server code here. API changes start in its `openapi.yaml`.
- Never change the Worship Lineup repository or its database.
- Features call `ChurchStore`. Only the account and sync code call `APIClient`.
- Keep the session token in the Keychain only.
- No GPL dependencies. ChordKit must pass its fixtures before any chord change merges.
- Stage mode must work with networking off. Run its UI test before every TestFlight.
- Keep song credits (title, writers, copyright, CCLI) on every import path.
- No personal data or content in analytics.
- Never commit keys, song exports or CSV files.
- Style for docs: no em dashes, short sections, plain language.

For how to build and run tests, see `CLAUDE.md`.

---

## 21. Open technical questions

- What is the oldest iPad the owner's team uses on Sundays?
- Does write-only calendar access allow updating events the app wrote? Check in R1.
- Can songs bought from the iTunes Store be read from the Music library for the own-audio player? Check on a device in R3.
- ~~GRDB or SwiftData for the local store, after a one-day spike? GRDB is the default.~~ Settled as built: neither. The store is one JSON file, `church.json`, written by `ChurchStore` (section 2).
- ~~How does a Just me player's device-only store move into the synced store when they buy Plus, and what happens to songs past 30 if Plus is refunded?~~ Settled in piece 6 (PLS-14): own songs sync as separate rows through `/plus/songs`, not through the church outbox. After a refund the songs stay on the device and the 30-song limit applies again to new songs.
- Which short name sits under the home-screen icon? It waits for the design team's proposal (PRD risk 8).

---

## 22. PraiseLineup: what the plan changes

The owner approved the plan on 2 November 2026 (PRD round 10, plan PRE-98). Piece 1 (Just me) is built. Each item names the build piece in PRD section 12.1 that does it. The backend repository's own `docs/TECH-SPEC.md` still describes one church per person and no purchases; pieces 3, 5 and 6 update it with their server work.

- **Name (piece 1).** The display name is now PraiseLineup. The bundle identifier is `com.rojcarranza.praiselineup`; the Xcode project, module and targets are now `PraiseLineup` (type names such as `ChurchStore` stay). The repositories and code carry the new name. The Focus filter is "Stage" (section 10).
- **Just me (piece 1).** A person with no account gets a store for their own songs and setlists that lives only on the device. First run stops waiting for an account (today `App/RootView.swift:36` holds it until there is one). Up to 30 songs of your own; group songs and starter songs do not count. Traditional folk songs join the bundled starter hymns once their words pass a copyright check (since PLS-445 those first starter songs are in no list; see `ios/README.md`, `PraiseLineup/Domain`).
- **Paste (piece 2).** ChordKit gains a parser for chords-above-words text: a line of chord names alone sits over the next lyric line, each chord placed at its column; labels such as "Chorus" become section directives. Tests use public-domain chord sheets.
- **Two kinds of group (piece 3, server and app; built in task PLS-11 with the tables keeping their church names, migration M010 adding `churches.kind` and `memberships.part`, `GET /churches` returning each group's kind, and push texts New note and Setlist published).** The server's church becomes a group with a kind, church or band. Existing rows become churches through a migration that keeps them. Words, feed kinds and push texts follow the kind (PRD 7.7): a band gets announcements and notes, and "Lineup published" (backend `Push.swift:38`) becomes "Setlist published". `/me` returns every group the person is in, with its kind and the person's role, and whether they own Plus; today it returns only id, name and the age check.
- **Several groups (piece 4).** Today the app opens only the first church the server lists (`Account/AccountModel.swift:63` and `:73`) and keeps everything in one `church.json` (`Domain/ChurchStore.swift:65`). The app (built in task PLS-12) keeps one store: the open group's rows in the store's own fields and each other group's rows parked beside them (`ParkedGroup`, `Domain/ChurchStore+Groups.swift`), swapped when a group is opened. Lineup and Library read all of them; sync works on the open group and refreshes only each parked group's dates and songs, keeping a parked song whose change or removal is still waiting in that group's outbox (`applyParkedSongs`); Settings and the sign-out warning count every group's waiting changes (`waitingChangeCount`). Adding your song to a group posts a copy to that group; the copy and the original never sync to each other.
- **Joining and leaving (piece 4).** Joining another group uses today's invite endpoints. Leaving calls `POST /churches/{id}/leave`, which the server already has (backend `Routes.swift:189-199`); `AccountModel.leaveChurch()` is called by the Leave sheet on a group's Members page. An only leader gets the server's refusal and hands over first. Leaving deletes that group's rows from the device and keeps the person's own songs.
- **Dates and sets (piece 5, server and app).** A date gets a kind (service, gig or rehearsal), a place, an optional load-in time and an ordered list of sets, each with a name, a length and its songs. Parts move from the fixed six in `Domain/Schedule.swift:16` to a list per group, with those six as a church's default. Stage mode walks the sets in order.
- **Plus (piece 6, server, app and App Store Connect).** One non-consumable StoreKit 2 product. The app reads `Transaction.currentEntitlements` at launch and listens to `Transaction.updates`; Restore purchase calls `AppStore.sync()` (App Store guideline 3.1.1, source 6). Buying asks the person to sign in first (Apple or Google), so the purchase belongs to an account. The app sends the signed transaction to the server, which checks Apple's signature and records it in the `entitlements` table the backend spec reserves. The server syncs a person's own songs only for Plus. StoreKit tests run against a local StoreKit configuration file; one sandbox purchase on a device waits for the owner's agreement on a card. The owner accepts the Paid Apps agreement and creates the product in App Store Connect.
  - **Free for now (PLS-320).** `Purchase/Payments.swift` is a build-time switch, off in every shipped build (`Payments.releaseEnabled`). Off: no 30-song limit, no Plus bar, count, sheet or Settings group, no Plus lines on sign out and erase, no App Store check at launch, and every signed-in account syncs its own songs (the server no longer answers 402). A later release that charges sets `releaseEnabled` to true; there is no server switch (App Store guideline 2.5.19). Debug builds turn it on for one run with `-plPayments`, and `PlusTests` and `PlusUITests` run with it on.
  - **As built (PLS-14, 3 November 2026).** Product id `com.rojcarranza.praiselineup.plus`. `Purchase/PlusStorefront.swift` wraps StoreKit 2; `PlusModel` buys, restores, listens for refunds and syncs own songs. Buy Plus signs in first (not signed in: nothing is bought). The receipt goes to `POST /plus/purchase`; the server's table is `plus_purchases`, not `entitlements`. A refund reaches the server when the app next sends its transaction (no App Store Server Notifications yet). A song carries `changedAt`; the newest copy wins. `Plus.storekit` is the local configuration file, attached to the scheme and used by `PlusTests`. `PlusTests` buy with the test session's `buyProduct`: on a new simulator, `Product.purchase()` in the launch that first loads `Plus.storekit` asks to sign in to a sandbox Apple Account and waits. A launch argument `-plStore ok|empty|offline` swaps in a fake store for pictures and UI tests. **Own songs (issue #78):** every round sends all of a person's own songs, split into requests of at most 512 KB and 500 songs, half of what the server takes (1 MB, 500 songs), and merges the last answer, which holds every song the server has. A refusal (402, 413 or any other answer that is not a success) shows under Plus bought in Settings as "Your songs did not sync." and why, and the other requests still go; no network says nothing; the next round that goes through clears it.
- **Unchanged.** Church features, the song chart, stage mode's look, Tools, ChordKit's transposing and the sync rules in section 6.

---

Built in task PLS-4 piece 9 (gigs, rehearsals and sets, M): a date has a kind (service, gig or rehearsal), a place, a load-in time and sets, each with a name and a length the leader types; the app shows the songs' total beside it, estimated at four minutes a song since songs carry no length. A lineup song names its set. The server keeps these on the Sunday row (migration M012) and the group's list of parts on the church (`PUT /churches/{id}/parts`); every new field is optional, so an older store or server still reads. The Date page, New date sheet and setlist editor are built from the wireframe and design-system components. Stage mode keeps one flat song list and shows "Set 1 · Song 1 of 5" per song, with "After the break" before a set's first song. `-plState band=1` starts a band with a gig and a rehearsal for pictures and tests.

## 23. Sources

1. npm: chordsheetjs (GPL-2.0-only): https://www.npmjs.com/package/chordsheetjs ; chords-db (MIT): https://www.npmjs.com/package/@tombatossals/chords-db
2. Apple, AVAudioUnitTimePitch: https://developer.apple.com/documentation/avfaudio/avaudiounittimepitch
3. TelemetryDeck: https://telemetrydeck.com/comparison/mixpanel-alternative/
4. Apple, SetFocusFilterIntent: https://developer.apple.com/documentation/appintents/setfocusfilterintent
5. Skip open sourced (January 2026): https://www.infoq.com/news/2026/01/swift-skip-open-sourced
6. Apple App Review Guidelines: https://developer.apple.com/app-store/review/guidelines/
7. Worship Drummer: https://worshipdrummer.app/
8. Apple forums, Apple Music DRM: https://developer.apple.com/forums/thread/94329
9. Spotify quota modes: https://developer.spotify.com/documentation/web-api/concepts/quota-modes
