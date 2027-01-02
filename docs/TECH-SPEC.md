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

Labels: **Fact** comes from a source in section 23.
**Inference** is a design judgement or an estimate.

---

## 1. Overview and principles

A native SwiftUI app for iPhone and iPad.
It is a client of its own backend, `praiselineup-backend`, a Swift server on Vapor (PRD Q13), which owns the data, the access rules and notifications.

1. **The backend is the security boundary.**
   The app hides what a role cannot do, but the server's access checks decide.
2. **ChordPro is the single source of truth.**
   A song is stored once; every view (key, capo, Nashville, lyrics only, arrangement) is computed on the device.
3. **Sunday never breaks.**
   Stage mode reads only the local store.
   No network is needed on Sunday.
4. **No silent destructive operations.**
   Revisions on every chart save; archive instead of delete; "your version or theirs" on conflicts.
5. **No GPL in the app.**
   ChordKit is new Swift code; ChordSheetJS is GPL-2.0-only (source 1).
6. **One door to the backend.**
   Features call `Store`.
   Only the account and sync code call `APIClient`.
7. **Free for now, no subscriptions.**
   Plus is a single non-consumable StoreKit 2 product, built and switched off while the app is free (PRD section 9, section 22).
   No subscription, trial or paywall code, and nobody meets a purchase screen.
   Round 7 had no StoreKit at all.

---

## 2. Stack

| Layer | Choice | Why |
|---|---|---|
| Language and UI | Swift 6, SwiftUI, Observation; iOS and iPadOS 27.0 minimum, built with Xcode 27.1; Liquid Glass through `glassEffect` with no older fallback | Native performance and Apple frameworks. Assumption: the team's devices run 27.0 or later |
| Type | Figtree (text) and Newsreader (large titles), static TTF files with their OFL texts in the app bundle (`ios/PraiseLineup/DesignSystem/Fonts`) | The design system's choice (PRE-9). Figtree is generated from its OFL variable source, because the delivered woff2 held a single weight. Figtree has no ♭, ♯ or Δ: every key, chord and note name, and the words that hold one, draws them in the system font, as the design's font stack (`--font-sans`) falls back to it (`PLFont.sansText`) |
| Design tokens | `ios/Tools/generate_tokens.py` turns `design-system/delivered/tokens/*.css` into `DesignTokens.generated.swift`; a unit test re-reads the CSS and fails on any difference | One source for colours, sizes and timings |
| Backend client | `APIClient` (`ios/PraiseLineup/Account/APIClient.swift`), written by hand over URLSession | The app does not use a generated client; see section 17 |
| Local store | As built: one JSON file, `church.json` in Application Support, written atomically by `Store`, with the outbox inside it; a file it cannot read is kept, never written over (section 6). GRDB was the plan (Inference, section 21) and is not used. | Offline store and outbox; see [ARCHITECTURE.md](ARCHITECTURE.md) |
| Audio | AVAudioEngine; AVAudioPlayerNode | Sample-accurate click, tuner input |
| Chord engine | `ChordKit`, new Swift code; as built a local Swift package (`ios/Packages/ChordKit`, section 4) | No GPL dependency (source 1) |
| Chord diagrams | chords-db JSON (MIT, source 1), bundled | Open guitar and ukulele fingering data, corrected and extended by `ios/Tools/patch_chords.py`; the piano keyboard is worked out from the chord, with no data |
| Sign-in | AuthenticationServices (Sign in with Apple; Google's sign-in page in the system's web sign-in sheet) | The Apple or Google token is exchanged for the server's session token (backend spec section 9) |
| Push | APNs registration; tokens sent to `PUT /devices/{token}` | Sent by the backend; a push also triggers a fetch |
| Calendar | EventKit | Writes the member's services into their own calendar |
| Analytics | TelemetryDeck HTTP intake, no SDK (section 14) | Anonymous signals; no personal data (source 3) |
| Focus | App Intents `SetFocusFilterIntent` | The only Focus hook apps get (source 4) |
| Session token storage | Keychain | Never in user defaults or files |
| Android later | Skip (free and open source since January 2026, source 5) | Reuses SwiftUI code on the same backend |
| CI | Infinitary's own review and checks, with the lint on the owner's Mac | TestFlight builds from the Mac |

---

## 3. Architecture

This is the planned architecture.
As built, the local store is one JSON file with the outbox inside it, not GRDB (section 2); [ARCHITECTURE.md](ARCHITECTURE.md) has the as-built diagram.

```
+--------------------------------------+        +--------------------------------------+
| PraiseLineup (iPhone, iPad)          |        | praiselineup-backend       |
| repo: praiselineup         |        | Swift server (Vapor)                 |
|                                      |  HTTPS |  Google Cloud Run, Netherlands       |
|  Features: Sunday, Library,          | <----> |                                      |
|  Practice, Team, Settings, Admin     |  JSON  |  openapi.yaml: one contract          |
|                                      |        |  Access checks on every route        |
|  Store (interface)             |        |  Apple and Google sign-in, sessions  |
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

This is the planned layout.
As built, four of its packages exist as local Swift packages in `ios/Packages/` (`ChordKit`, `ChordDiagrams` and `PracticeAudio`, which use ChordKit, and `Domain`, which uses ChordKit and PracticeAudio and whose `StarterSongs` target holds the starter songs), each with a test target of its own that `swift test` runs on the Mac; the other modules are folders in the app target under `ios/PraiseLineup/`, and Spotify's SDK is the one remote package; [ARCHITECTURE.md](ARCHITECTURE.md) lists the folders as built.

```
praiselineup/
  App/                          # app target, entry, navigation (tab bar, iPad sidebar)
  Packages/
    Domain/                     # models, roles, rules as pure functions
    ChordKit/                   # parse, transpose, capo, Nashville, arrangement
    PracticeAudio/              # metronome, tuner, pad, backing band
    Backend/                    # Store over APIClient; session token in Keychain
    SyncStore/                  # GRDB schema, outbox, change fetch
  Features/                     # Sunday, Library, Practice, Team, Settings, Admin, Onboarding
  docs/                         # PRD.md, TECH-SPEC.md
```

Rule: views and features call `Store`.
Only the account and sync code call `APIClient`.

---

## 5. Modules

| Module | Responsibility |
|---|---|
| Domain (`ios/Packages/Domain`, a local package that uses ChordKit and PracticeAudio and no UI framework) | Church, Team, Member, Song, Lineup, Rota, Post; role rules as pure functions with unit tests that `swift test` runs on the Mac; its `StarterSongs` target holds the starter songs, and its `SongForms` target the made-up songs of the round-trip check, which the app does not link |
| ChordKit (`ios/Packages/ChordKit`, a local package) | ChordPro parse; transpose with correct sharps and flats; capo; Nashville; lyrics only; arrangement expansion; credits directives |
| ChordDiagrams (`ios/Packages/ChordDiagrams`, a local package that uses ChordKit) | Guitar and ukulele fingerings and alternatives per chord from chords-db, bundled so they work offline, corrected where a fingering sounded notes outside its chord, a reader that turns any spelling of a chord's quality (`ma7`, `Δ7`, `m7(♭5)`, `6/9`, `sus`, `2`) into its notes, a lookup that shows only fingerings that sound the chord (a chord with none shows the largest simpler chord inside it, with a line saying so; a guitar slash chord with no fingering that has its bass lowest says, for each fingering, whether that shape plays the bass), and a piano keyboard worked out from the same notes; a sheet when a chord is tapped (a long press in stage mode), with a Guitar, Ukulele and Piano switch remembered on the device; with a capo, the shape played, and on the piano the chord as it sounds |
| SongView | The shared toolbar for song chart, practice song and stage mode: key picker, capo, lyrics only, metronome, Nashville, diagram strip, text size; applies the personal or team key (PRD 6.1 C). The metronome bar drives beat lights and auto-scroll from the click's beat callbacks. Also Fit, Columns, A− and A+, and the Notes switch |
| FitLayout | A custom SwiftUI `Layout` that places sections in one, two (the Auto default), or three columns and finds the largest text size at which the whole song fits. On wide displays, a third column is used only when every chord line fits one row (section 9) |
| SongNotes | Notes anchored to a section and line; private or shared; shown beside their line; hidden by one switch |
| PracticeAudio.Metronome (in `ios/Packages/PracticeAudio`, a local package that uses ChordKit) | Lookahead scheduling on the audio clock, accents, count-in, tempo map per lineup, background audio |
| PracticeAudio.Tuner | Microphone input tap, YIN pitch detection, cents display |
| Backend | `Store` methods over APIClient; session token handling; maps server errors to messages |
| SyncStore | Local tables, outbox, one-call change fetch from `/changes?since=`, conflict prompts |
| Stage | Full-screen lineup, idle timer off, page turns by swipe and keyboard, long press for a chord diagram, Focus filter |
| Feed | Posts and announcements, report, block, and a member's "Request a song" (a post whose words start with `[song request] `, read back as a song request card) |
| Admin | Owner-only screens for announcements, flags, config and church status |

---

## 6. Local store and sync

- **Kept on the device:** every lineup of the member's churches published in the last 14 days and the next 30 days, all songs those lineups use, the member's preferences, and the starter library.
- **Fetching:** a full refresh runs on launch, on returning to the app, on pull-to-refresh, Sync now, when a push arrives, on a group switch and every 5 minutes while the app is open.
  One call to `/changes?since=` returns every changed or deleted row since the last sync.
  There is no live connection, so the app uses no battery while idle (Inference).
- **Writes:** saved locally first, then sent from an outbox in order when online.
- **Saved fields:** a field of `church.json` that an earlier build did not write is a plain value, not an optional.
  Its `init(from:)` reads a missing or null key as the field's default (`KeyedDecodingContainer.decode(_:default:)`, `Domain/SavedField.swift`), and every key keeps its name, so the file and the server contract do not change.
  An optional is left only where nil says something an empty value cannot, and its comment says what.
  The keys the app has always written stay required: a file missing one is kept aside as unreadable (`StoreFile`), not read as empty.
  A field added later to `SavedState`, `SyncState`, `SongPrefs`, `GroupRows`, `GroupDateSummary`, `GettingStartedState` or `SongConflict` must also be read in that type's `init(from:)`, and, for `SavedState` and `GroupRows`, written in `SavedState.encode(to:)`, which lists every key by hand (`SessionTests` saves and reads back every `GroupRows` field): a field left out still compiles, then is lost at the next launch and save.
- **Several groups in memory and in the file:** the store holds every group the same way, the open one too: `SavedState.groups` maps a church id to a `ParkedGroup` (who is in it, its dates and its rows in `GroupRows`: songs, services, lineups, ready marks, team tempos, feed, sync row, shared drawings and shared notes), and `openGroupID` says which one is open.
  Opening a group moves that id and no row.
  `SavedState.services`, `team`, `sync` and the other names of the old open-group fields read and write the open group's rows (`currentRows`), and `Store.inGroup(_:_:)` points them at another group for one call (`SavedState.focus`), so no row is swapped.
  The store's own calls write to whichever group is open, so a form that does not name its group keeps the one it was opened for (`FormGroup`, held by `GroupForm` for as long as the sheet is up): once another group is open its Save is locked and says why, and `FormGroup.save(in:_:)` and `ask(in:_:)` then write and send nothing.
  What such a form reads is its own group's too: its name and words are in `FormGroup`, and the roles and people it fills a date with are kept in `FormPeople`, since the store then tells of the group that is open, or of the sample church when none is.
  A list of members (`FormGroup.members(in:)`) is empty from then on.
  A page that is not a form, such as a date's page, keeps its date's id instead: a date made on the phone goes by its start time and its group's id until the server gives it one (`SavedState.newServiceID(for:)`), so the id finds no date of another group, and a write for a date the open group does not hold (`Store.holdsDate`) saves nothing.
  Deleting a church event and reporting or removing a post ask the same of the event and the post.
  The setlist editor of a group's next date has no date's id to keep, so its place in the navigation names the group (`DateRoute.lineupEditor`): an iPad makes the page again each time its section is chosen.
  The rows while no group is open (the sample church, Just me) are `looseRows`; the first group to open takes them, unless the server's list named it before it opened.
  A song that version 0.7.0 or earlier left there, shared to Mine while the Welcome pages showed, becomes the person's own when the file is read (`SavedState.claimLooseSongs`).
  The file keeps the shape every release has written, so a file from the current release reads and an older build can still read what this one saves.
  The top-level keys of `church.json` are the person's own: `customSongs` (this person's own songs, `own` true, then the open group's), `deletedOwnSongs`, `prefs`, `ready`, `memberName`, `revisions`, `sessionState`, `justMe`, `plus`, `setlist`, `showStarterSongs`, `songbookPicks`, `libraryName`, `libraryNameHintSeen`, `libraryLooks`, `guide`, `groupGuide`, `starterSongsUnsent`, `starterSongsOwner`, `myAway`, `starterPrefsUnsent`, `localParts`, `ink`, `lineNotes`, `membersByAccount`, `heldSettingsCounted` and `marks`.
  The open group's rows are saved beside them under their old keys (`services`, `lineups`, `readyByDate`, `teamBpm`, `dismissedAnnouncement`, `team`, `sync`, `sharedInk`, `sharedLineNotes`), and its who-is-in-it fields inside `account` with the person (`church`, `teamID`, `teamName`, `members`, `inviteCode`).
  Every other group is saved under `parked`, by church id, as a `ParkedGroup` (`church`, `teamID`, `teamName`, `members`, `inviteCode`, `rows`, `dates`, `owner`, and `ready` from before marks were kept per date).
  A file saved before `rows` held a group's rows each beside the others still reads once.
  `StoreAreasTests` reads a file the previous release saved from the two-group seed (`Fixtures/Store/church-two-groups.church`) and saves it back with the same values.
- **Looks of the libraries (issue #1270):** a group's look and the look of Mine, Catalog and the Songbook are one type, `GroupLook` (`Packages/Domain`): a `GroupIcon` and a `LookColor`, a named `GroupColor` or a `CustomLookColor` kept as `#rrggbb` as the person picked it.
  `CustomLookColor.shades(dark:)` works out what is drawn from it, so that the icon on its tile and the name on its tag read at 4.5:1 or better in light and dark; `GroupLookTests` measures the nine, and `LookContrastTests` a grid of the custom colors, or every one with `TEST_RUNNER_PL_EVERY_COLOR=1`.
  A key this version does not know draws the group's automatic look or the library's original one; an automatic look is never gray or a custom color.
  `AccountModel.setLook` sends a group's pick, `PUT churches/{id}/look`, before the phone keeps it.
  A 404 is an older server's answer to everybody, and every server's to a person who is out of the group, so the app then reads the list of groups: with the group on it the pick stays on this phone, and without it the group leaves the phone and the sheet stays open and says why it cannot be saved.
  `SavedState.libraryLooks` (`LibraryLooks`) keeps, for each of the three, the look, whose it is and whether the account has it, and every move goes through its methods.
  `AccountModel.setLibraryLook` saves a pick first and then sends it, `PUT me/library-looks/{library}` or, for the original look, `DELETE`, one at a time; an unsent one goes again when the app opens or comes back signed in.
  The `libraryLooks` of a `GET me` answer replaces only looks with no pick made since that answer was asked for; a pick made signed out goes to the account at the sign-in unless the account has its own look for that library.
  Signing out with Keep songs keeps them on the device; Start over, erasing and Delete my account clear them.
  The test and live servers have that route, the six newer icons, gray and custom colors, and neither goes back to an older release once a build with them is out: an older one answers 404 to a pick for one of the three, which waits on the device, and 400 to a group's gray, newer icon or custom color, which the sheet shows as an error and does not keep.
- **The Songbook switch (issue #1650):** the switch follows the account (`showStarterSongs`): a change the server has not heard stays marked (`starterSongsUnsent`) and goes at the next launch or sign-in of the person who made it.
  A sign-out that keeps the songs notes whose choice stays on the phone (`starterSongsOwner`), and a sign-in the server ended names that person itself; when somebody else signs in, the choice leaves the phone, sent or not (`SavedState.handStarterSongs`, `docs/state-machines/SongbookSwitch.tla`).
  A choice a Just me player made with nobody signed in goes to the account they sign in to.
- **Areas of the store (PLS-1102):** `SavedState` stays the one value `church.json` holds, in an unobserved property of `Store`.
  The store also holds eight observed values cut from it (`StoreAreas.swift`): songs, lineups, groups, ink and notes, practice, prefs, sync queue (the outbox, versions, conflicts) and sync bookkeeping (the two times a round's end writes, `since` and `lastSyncedAt`).
  Each is an `Equatable` slice, keyed by group id for what each group holds, and a write rebuilds the slices and assigns only the ones that changed, so a reader is told only when an area it reads changed.
  A read names its areas with `reading(.songs, .groups) { ... }`; a read through `state` registers every area except sync bookkeeping, so the end of a sync round redraws no screen (PLS-567) and Settings' sync line reads `.syncBookkeeping` itself.
  A field added to `SavedState` is copied into the slice of the area it belongs to, or a write to it tells no reader; `StoreAreaFieldsTests` writes every stored field of `SavedState`, `GroupRows`, `ParkedGroup` and `SyncState` and fails by name when no area value changes or a field has no writer.
  `GroupStore` (who the person is: `isJustMe`, `account`, `me`, `kind`, `isSynced`, `churchName`, `teamName`, `parts`), `SongStore` (`song(_:)`, `isParkedSong`, `currentSongID`, `canRemove`) and `LineupStore` (`services`, `nextDate`, `lineup(for:)`, `service(_:)`, `isUsed`, `isReady(_:on:)`) in `Store/AreaStores.swift` read only their areas; `Store` keeps the same methods and forwards to them.
  Every other read a screen makes (the list of groups, `people`, the Library's entries, the announcement, the getting-started cards, the schedule, the setlist and the rest) goes through `contentState`, which registers the songs, lineups, groups and practice areas, or through `reading(...)` with the areas it names (the sync queue for waiting changes, settings for a song's prefs, ink and notes for drawings).
  So a screen is not redrawn by an ink, note or settings write unless it shows one. `StoreRedrawTests` reads each of them after those writes and expects no redraw.
  Library's model is kept while the songs, groups and practice slices stand (`libraryRevision`) and built again after a write to one of them.
- **Failure logs:** with `os.Logger` through `PLLog` (`Domain/PLLog.swift`), subsystem `com.rojcarranza.praiselineup`, one category per area: `store` (`church.json` read, encode, write), `sync` (a request not sent, refused or not decoded, with an invite code or push token in its path hidden; an own song or drawing not encoded or decoded; the other groups' changes not sent), `practice`, `account`, `notifications`, `listen` and `share`.
  Key names, ids and error kinds are logged public; a song's words, a person's name and post text never are.
- **Conflicts:**
  - Small fields (ready marks, tempos, notes): last write wins.
    A ready mark belongs to a date's song: `ReadyMarks` (`Domain/ReadyMarks.swift`) keeps the person's marks by date id and song id, and a pull reads them for every held date from the server's per-lineup-song marks; the marks of a date that has passed or left the schedule end.
    A mark the server takes is kept as its answer at once (`Store.serverTookReady`), since a group that is not open has its date list read, and so its marks refreshed, without the `/changes` that would repeat the mark.
  - Can't make it (PLS-289): a member's "Can't make it?
    Tell Anna" on a published date queues `cantMake(sunday)`; it is sent as the state it ended in (`PUT` told, `DELETE` taken back) and the mark is kept on the device (`SyncState.cantMake`).
    The server also sends the person's own answer on every date it reads (`DateDTO.cantMake`, PLS-545), so a second phone or a reinstall shows it, and the phone adopts it unless its own answer is still queued; a date moved by 12 hours or more comes back as not answered (the server's rule; the threshold is unverified from this repository).
    A refusal (the date is a draft or gone) drops the mark; in a blocked group the notice waits with the mark kept, and goes once the block ends.
    A leader's full refresh reads the list into `SyncState.unavailable`, and the Schedule marks those people's parts "can't make it" and shows a count badge.
    `Rota` (`Domain/Rota.swift`) gives each person on a date one standing (a can't make it notice before away), the badges count only people with a part, as the rows mark them, and the assign sheet and a band's date page show the same marks; a leader reads the list for a date whose edit waits too.
    The server's push to the leaders names the kind of date and the group, never the person.
  - Away dates (PLS-327): a person marks the days they can't serve from the Schedule's Away dates row, once for every group they are in.
    The list is the person's, not a group's, so it lives outside the outbox in `SavedState.myAway`, tagged with the signed-in person's id; a change marks it unsent and the next round, light or full, sends the whole list with `PUT me/away`, which the server keeps as sent.
    Right before that it reads `GET me/away` and joins the two lists (`ListMerge`): a day marked or taken off on another phone since this one last read them stays so, and a day goes only when the person took it off on one of their phones.
    Each change is counted from `MyAway.heard`: the server's list it was made on, with a day taken off here in it and one added here not (`counting(from:to:)`), so what was done last here with a day holds, also when it was marked and taken off again.
    Two cases are left to the server, which keeps the list as sent: a change on another phone in the moment between that read and the send, and a day taken off there after the answer to a send was lost.
    A change made while signed in with no group open (they are in none, or the list of their groups is not read yet) waits the same way and goes in the first round once a group is open (issue #1588, `docs/state-machines/AwayDates.tla`).
    A full refresh reads `GET me/away` unless a change is still unsent, so a change made on another phone shows here.
    Both go on while the owner blocks the open group, since the list is in no group (issue #1691).
    Days added on a phone that has never read the person's list, such as a new phone whose first full refresh is slow or fails, are not sent as the list (issue #1592, `docs/state-machines/AwayFirstRead.tla`): they wait marked `MyAway.unread`, join the server's days at the first read, and the joined list goes in the next round.
    A server without the route (404) keeps the list unsent until a full round finds it; any other refusal (such as more than 100 ranges) brings the server's copy back and Settings' sync line says why.
    Signing out clears the list.
    While the server has ended the sign-in, the list stays on the phone under that person, hidden, and nothing changes it (`Store.setMyAway`); the same person signing in again finds it as it was, an unsent change still to be sent (issue #1544, `docs/state-machines/AwayDates.tla`).
    When somebody else signs in, their own list takes its place, and nothing of the first list counts for them (`SavedState.ownAway`).
    A range is two Gregorian day names (YYYY-MM-DD) read in the phone's time zone, so a time zone never moves one.
    A leader's full refresh reads the group's members' ranges that have not ended into `SyncState.away`; the Schedule shows an "N away" badge on a date and "Ruth is away" on her part, and the rota editor names who is away that day and marks their chips.
    A member sees only their own.
  - Chart text: the app sends the song with the version it started from.
    If the server answers that a newer version exists (409), the app shows "your version or theirs".
    While a set plays the question waits, and it is asked once the set ends (`Store.conflictToAsk`).
    A song saved again while that send is on its way keeps the newer words on the phone: an accepted answer gives only its version and the newer save goes next, and a refused one puts the newer words in the question.
    Both are kept as revisions.
    When the answer to a save was lost, the server refuses the repeat although nobody else changed the song.
    So the phone keeps what it sent until the server answers (`SyncState.unheardSongSaves`), takes a refusal whose copy says the same as one of those saves as that save's answer, and sends what was saved since as a change on it, without asking (`SavedState.takeOwnSave`).
    Use mine is sent as a change on the version the person was shown (`SongConflict.theirsVersion`), so a teammate's newer edit pulled while the question is up answers 409 and asks again.
    The question holds the chord marks and added chords the person has on their own version, with its chart (`SongConflict.myChords`), since the teammate's chart is in the library meanwhile and matching drops a mark whose chord it changed.
    Use mine and Bring mine back put them on the song again and keep any the person made since on another device (`SongPrefs.takeBack`); they go to the server after the song.
    Edit chart and the song editor hold them from when they opened (`SongEditorOpening`), because a pull can bring the teammate's chart before Save.
    Save on a person's own song, which has no question, puts them back too when their other device's chart came in meanwhile (`Store.saveUnasked`).
    When a leader deleted the song meanwhile, or archived it while no date uses it, the question says it was removed and Bring mine back saves the person's version as a new song (`SongConflict.after(_:)`).
    It says so from the first time it is asked, also when the refusal is how the phone hears that the song was archived: the phone then reads the group's dates before it asks, since one it does not have yet may play the song, or one it has may have let it go (`SavedState.asksOnceDatesAreRead`).
    The new song gets what the person put on the old one: their settings, chord marks, added chords, typed notes and drawings, unsent and shared with nobody (`SavedState.takeMyPart`).
    The song editor's Save as a new song, for a song removed while it was open, does the same (`Store.saveAgain`).
    A person's own song has no copy left to read from, since its delete wipes what was on it at once, so `Store.deletedMarkup` holds that in memory, until the app closes or Start over, and the new song gets it from there.
    What a teammate shared stays on the old song, and nothing is sent for it.
    A song page that shows the removed song, in the Library or opened from no date, turns to the new song (`AppPlace.after`), and Edit chart left open on it goes on as an edit of the new one.
    Edit chart keeps the song and the server version it opened on: Save for everyone on a song a teammate changed meanwhile, its tempo as much as its chart, asks the same question before anything is sent (`ChartEditSession.save`, `Store.saveChart`).
    A song a teammate removed meanwhile is asked about as removed, and its page stays open while Edit chart holds a change for everyone that is not saved (`SongPageModel.song`).
    A deleted song the server never held, a person's own or a group's not sent yet, has no version to ask about: its page stays while there is unsaved work on the song, and Save, Done and Edit as text ask whether to save it as a new song, as the song editor does.
    Nothing is written before that answer; the new song goes to the library the old one was in, under the same id, with what the person had on it and what the edit changed (`Store.saveAsNew`).
    Once a group has left the phone, as after Sign out, Save on its song writes nothing and offers no new song: the group's words stay in the group.
    The song editor does the same: it keeps the song and the server version it opened on, and Save on a song a teammate changed since asks that question; with nothing typed it leaves theirs and sends nothing (`Store.saveFromEditor`).
    A pull, a text edit or Use mine that changes a chart matches the person's marks and added chords to it at once, not when the song page opens.
  - Versions (song page, Edit chart): a group song's Versions sheet reads `GET churches/{id}/songs/{songID}/revisions` (`SyncEngine.serverRevisions`) when it opens, so every save for everyone is listed on every device, numbered as the server numbers it, with the versions this device kept for a sync conflict that the server does not hold ("Kept from a sync conflict", `SongRevision.merged`), so an edit that lost a conflict stays restorable.
    A server version carries only the chart text, so Restore puts that chart into the editor and the song's title, key and tempo stay as they are.
    `serverRevisions` answers `ServerVersions` (`list`, `notOnServer` or `unreachable`) and the sheet holds one `VersionsLoad` value: no rows show until the first answer, so a row never changes under the finger; a song that is not on the server (a typed or Just me song) lists the last ten versions kept on this device (`SavedState.revisions`); a server that answered with a refusal (such as a 404 for a deleted song) or a reply this version cannot read also answers `notOnServer`; only when the server cannot be reached does the sheet say so and offer Try again, instead of saying no versions exist, and still lists the versions this device kept for a sync conflict.
    `VersionsLoad.after` is the one move: an answer moves it only from loading, and Try again only from unreachable back to loading.
- **A group's whole date list:** `/changes` tells of a date once, to whoever the person was then: a part given to somebody the phone does not know yet arrives without them, and a new role changes which drafts the server gives without changing a date.
  So each read of a group's members or of the person's role makes its date list due (`SyncState.dateList`, a `DateList` moved only by `after(_:)`), and the next pull of any round also reads `GET /churches/{id}/sundays`, past dates included.
  `SavedState.applyDateList` takes it as the whole list: a date it does not name leaves the phone, and a date with a change waiting in the outbox stays as it is and keeps the list due.
  A full refresh reads the members, so it reads the list each time; a light round reads it only when the last answer was lost or left a date out, or when a date made here took the place of the server's copy of it (its first save was answered on a later try).
  For a group that is not open, a full refresh puts the same list in that group's own rows (`Store.applyParkedDates`) and makes Home's list from them, so the group opened without a connection shows what Home showed.
  A date of that group whose change still waits stays on Home and in Calendar as the person left it, and shows the server's words again with the first read after the change is sent.
- **Past dates (Earlier list):** the phone keeps past dates and the server never drops them.
  `Store.earlierDates` lists dates before today for Home's Earlier list and Schedule; a past date's page is read-only, apart from a leader's Remove (below) and its Practise in stage mode button, which starts a run with `practice: true` (`StageRun.isPractice`, set when `Store.isPassedDate` is true); `Store.stagePlaces` reads the whole schedule so a passed band date keeps its set lines.
- **People by account (PLS-587):** a date's parts, blocked teammates, a waiting block and a post's author name a member of the group by their account (`PersonKey.account`, `Domain/PersonKey.swift`), since the server names everyone whose sign-in carried no name "Member" and two people may choose the same name.
  A person without the app keeps their name (`PersonKey.name`), which is unique in the group, and so do the sample band and Just me.
  An add carries a `clientID`, kept for that group and name until the server answers it, so an add sent again after a lost answer gets the person it made, also once another leader renamed them or linked them to a member (`AccountModel.addPerson`).
  The key is kept in memory: after a sign-out or a restart the next add is a new one.
  Before the phone adds one it also reads the group's list of them and takes the person who is on it under that name, since another phone may have added them and an older server ignores the key.
  The names on screen come from the member list, so a rename moves no saved row.
  In `church.json` a name is saved as the plain string earlier builds saved and an account as `{"account": id}`.
  A store saved before is moved once at launch (`SavedState.keyMembersByAccount`, marked by `membersByAccount`), in the open group and every parked one: a name one member has becomes their account; a name several members share puts a date's part on the first of them, which is what earlier builds sent, drops a saved or waiting block on that name (the server's block list, read back, names the right account), and makes the group read its dates again from the server.
  A post not yet sent becomes the person's own: the signed-in account's in the open group, and in a parked one the group's `owner`, or the signed-in account when it has none.
  A store this build starts or erases is marked as moved, so the move never runs on it.
- **Who served and has left:** a date that has started (`GroupDate.hasStarted(at:)`, the server's own test of a past date) keeps everyone the server has on it, also a member who left or was removed and a person without the app who was removed or linked to a member; a date still to come never names one of them.
  All of it is in `Sync/SavedState+People.swift`: reading a date (`parts(of:)`) keeps an account that is not in the member list on a started date and the server's id of each person without the app (`GroupDate.people`), and a save (`partsToSend(of:onServer:)`) names them again.
  A removed person stays in `SyncState.people`, marked by `deletedAt`, and no picker lists them.
  The server sends only the id of an account that left, so a started date shows Former member there (`Store.name(of:on:)`).
  When the server refuses a list, the phone reads the members, the people and, if the list still names somebody gone, the date, and sends the list once more with that part as the server has it now.
  The server takes a list that names a member who left only since the backend's rule for past dates; an older one refuses the whole list, so an app with this ships after it.
- **A store file the app cannot read (issue #1181):** `StoreFile.load` (`Store/StoreFile.swift`) reads `church.json` at launch.
  A file that does not decode (a field whose type changed, a write cut short) is moved aside unchanged as `church-unreadable-<UTC time>.json` in the same folder, and a new store starts and saves to `church.json`.
  A file that is there but cannot be read at all is not proven broken (a protected file read before the phone's first unlock can fail this way; unverified on a device), so it is left in place and `Store` saves nothing that launch.
  Each case is logged to the unified log, subsystem `com.rojcarranza.praiselineup`, category `store`, with the reason (for a file that does not decode, the field that failed) and, when one was kept, the kept file's name; nothing is shown on screen and nothing leaves the phone.
  Nothing reads a kept copy back yet.
  The kept copies go when a person signs out for good, whatever they keep, when somebody other than the account a copy names signs in (`StoreFile.mayBelong`), and when the device is erased; one group leaving, or a sign-in the server ended, leaves them, since the app cannot tell whose words a file it cannot read holds.
  Erasing the device also deletes a file left in place and `church.json` itself (`Store.eraseFiles`, section 7).
- **Who the phone holds (`Store/HeldMarks.swift`):** beside `church.json` the folder `church-held` holds an empty file for each group on the phone and for each person it holds them for, and `church.json` lists those marks under `marks`.
  A phone with no free space refuses to write a new `church.json`, and a delete needs no space, so whoever leaves is taken off here first; a launch that finds a `church.json` naming somebody whose mark is gone forgets them, as if they had just left (`SavedState.forgetUnmarked`).
  The folder with no `church.json` beside it means an erase was cut short, and the launch runs it again (`Store.finishLeaving`).
  A store saved before there were marks lists none, and nobody in it is taken as gone.
- **Stage mode** reads only the local store, so Wi-Fi never matters on Sunday.
- **As built (piece 6, `ios/PraiseLineup/Sync`):**
  - The outbox holds markers that name a thing (a song, a Sunday's lineup, a ready mark), not request bodies; the body is built from the store when sent, so repeated edits coalesce.
    Pending local changes win over pulled rows.
    The outbox is one value (`Sync/Outbox.swift`): the waiting changes and the one on its way, moved only by `Outbox.after(_:)` (enqueue, begin, finish, refuse, offline, discard, rename).
    Finishing or refusing acts on the change on its way, never on the first row; a delete queued while a song, date or event save is on its way waits behind it and a queued delete is renamed with its song.
    It is saved as one list, so `church.json` is unchanged.
    A new event, date or group song deleted after its first save started is still sent, then deleted, because the save may have reached the server with its answer lost (one `FirstSave` value per local id in `SyncState.firstSaves` keeps the key and what the save needs, moved only by `FirstSave.after(_:from:)`; it replaced `songClientIDs`, `sundayClientIDs`, `eventsTried`, `eventsLeaving` and `sundaysLeaving`, which a store saved before still reads and moves into it at launch; a song stays in the store, hidden, and a date's first save is built from the kept copy).
    A first save that is refused keeps its key, since the server may hold the thing from an earlier send whose answer was lost.
    The phone's own refusals count too: a song from a person who no longer leads and a date in a church with no team are never sent.
    A phone that does not know the person's team, as in a group first opened offline, asks the server for it before it sends a new date or post (`AccountModel.team(of:)`).
    From a refusal until the next send (the `refused` phase) a delete drops only the thing on the phone and its key, because the pull after the refusal lists the server's copy beside it.
    `SyncEngine.firstSave` tells the value of a song's or a date's refusal, since a setlist sends its new date and new songs under its own change.
    Only `Outbox.after(_:)` changes the outbox: `SyncState.outbox` is `private(set)`.
    A sync round keeps the group that was open when it started (`GroupScope` addresses its rows): what it sends and reads goes to that group's address and its answer to that group's rows, even if another group is opened meanwhile.
    The requests the account makes itself keep the same rule: what the server answers about a group's people, its members or the person's role in it is written to that group's rows, or dropped once the group is not on the phone (`AccountModel`, `Store.inGroup`).
    Only a group the person joins or makes opens over another; a group read at sign-in or launch opens while none is open, and a refresh opens nothing (`AccountModel.Opening`).
    After its own group every round, light or full, also sends every other group's waiting changes, and what goes wrong in one of them keeps that group's changes without changing how the round of the open group ended; a tempo, drawing or note on a parked group's song is queued to that song's own group, and Versions asks that group's address.
  - Two kinds of round (cost plan PLSB-8, piece 2).
    A light round sends the queue, then makes one `/changes` call and nothing else, unless the group's whole date list is still due (above); it runs every 30 seconds while the app is open (so a ready mark reaches the leader within a minute) and 1.5 seconds after a change is queued, so an edit still goes up within 1.5 seconds.
    A full refresh is a light round plus the members, the groups list and the other groups' dates, `/starter-songs`, the team feed and `/blocks`; for a leader it also reads `GET sundays/{id}/unavailable` for each of the next eight published dates, so the Schedule can mark who cannot make it (PLS-289), and `GET churches/{id}/reports` into `SyncState.reports` for the review list on Members (PLS-352); every full refresh also reads this person's away dates and, for a leader, `GET churches/{id}/away` (PLS-327), and the group's whole date list (above).
    The groups list is read for a person with one group too, and every group on it, the open one included, takes the list's record: this person's role in it, its name, look, licence number and parts (the phone's parts stay while a change of them waits).
    A person made a leader of the open group since then also gets its invite link, by one read of the group, and a person taken out of it loses it.
    A group that opens in the place of one the person was taken out of is read again in that same round, so a change of it the server refused shows as the server has it (`SyncEngine.flushOthers`).
    A change that first reads its group (a corrected key name, a key on a catalog song) and finds the group gone for this person (404) leaves that read there, and the round goes on to the groups list, which takes the group off the phone (`SyncEngine.canRead`).
    Something added or changed that the server answers with 404 is refused only when the group can still be read: for a person who is out of the group it waits whole, and goes once they are in it again, here or on another phone (`SyncEngine.refusal`).
    A report of a post made meanwhile is let go (`OutboxOp.waitsWhileOutOfGroup`), and a removal, a settled report and the end of a live set take the 404 as done.
    It runs on launch, on returning, on pull-to-refresh, Sync now, a push (while the app is open or when tapped, piece 7), a group switch, and as the loop's round once 5 minutes have passed since the last one.
    A muted kind sends no push, so its feed waits up to 5 minutes.
    A list of groups asked for before the person joined, made or left a group may be from before that, so it is dropped and the next full refresh asks again (`AccountModel.listGroups`; the launch refresh reads its list the same way, and a sign-in, which needs the list, asks again at once).
    An answer to a leave that comes after they were taken out of the group and are in it again takes nothing off the phone (`ReadOrder.Topic.joined`).
    A person who joins a group still on the phone gets the whole group read again, and a post they removed or reported while they were out of it, which the server never took, shows again (`Store.rejoined`).
    A list asked for before they changed a group's name, look or admin is used, with the phone's newer record of that group in place of the list's.
    A launch or a return to the app, a sign-in and a full refresh can read the same thing at once, and the answers can come in any order.
    Each read takes a number as it leaves (`Account/ReadOrder.swift`), and its answer is kept only when no read of the same thing that left later was kept before it.
    That holds for the list, a group's record, its members, team and invite link, its people without the app, a closed group's songs, events and dates, `/changes`, this person's own account, and the app's status.
    A change the person makes here to one of these, and a waiting change sync sends, counts as a later read once the server has answered it.
    An answer that was overtaken, other than the list, is asked for again at once.
    Only the read that opens or refreshes a group, which takes the parts nobody read later, and the app's status, where a later answer holds everything, ask no second time.
  - `/changes` lags 2 seconds, so rows can arrive twice and merging is idempotent.
    A date with a change still waiting on the phone is left out of the answer, and `since` then stays where it was, so the next pull brings that date again.
    That holds too when the answer says the date was deleted, as one from before the person could see a draft does (`SavedState.takeDates`): the date stays until the server has answered the change.
    When somebody did delete it, the server refuses the change, Settings says so, and the whole group is read again, which takes the date off the phone.
    The app reads `/starter-songs`, the team feed and `/blocks` on each full refresh.
  - The server's starter library is empty, so a bundled hymn becomes a church song the first time a lineup uses it; one of the eight retired starter songs (PLS-445) becomes an ordinary, listed church song the same way.
    The Sunday link is kept in the server's `notes`.
    A song's reference links (Spotify, Apple Music, YouTube; `Listen/ReferenceLink.swift`) are set per lineup song in the setlist editor and ride as the last lines of that lineup song's server `notes`, one address per line; the app splits them back out on a pull.
    They open from the setlist rows and the song page's Listen sheet.
  - The licensed catalog (library layer 3, PRD section 8; PLS-310) is read on every full refresh, for every church the person is in, open or not, and in a round that sends or brings a key on a catalog song, whatever its `licensed-catalog` switch says (PLS-731): `GET churches/{id}/catalog-songs`, the catalog songs the church is offered (the switch is on for it and the licence runs) and, sent as archived, the ones a date of the church holds that it is no longer offered, so a new phone plays that date after a licence ends or the switch goes off.
    Library lists a catalog song only while the switch as the phone read it (`SyncEngine.catalogSwitch`, wired to `AppStatusModel.isEnabled`), the server and the licence's end all offer it.
    A band never asks, and a 404 (a server without the catalog) means none; offline, or any other failed read, keeps what the phone holds.
    The songs are kept per group in `SyncState.catalog`, so they park and leave with the group, and carry `Song.licence` (`Domain/SongLicence.swift`: who licensed it and until when), which adds a credit line under the chart and keeps them out of every group change: they are not the group's songs, so nobody can save, delete or copy one.
    Library lists them under a Catalog chip.
    Any other catalog song, sent or kept from before, stays only while a held date or the Just me setlist plays it, archived (`SavedState.applyCatalog`).
    The server answers a song by id only to a church it offers the song to or one with a date that holds it.
    `/starter-songs` never carries a catalog song; the app leaves one out if it does, so the Songbook stays.
  - Offline or a 5xx keeps the queue; a 401 ends the session (`Session.ended`: the open group's rows, its queue included, park under the person and stay hidden until the same person signs in again) and a 426 (too old) keeps the queue; other 4xx drops that change, the next pull reads the whole group once (the open group's `since` is cleared) so the phone shows the server's copy again, and Settings shows the refusal until a round ends with nothing refused.
    A refusal in a group that is not open has that group read at once, or at the next round when that read fails (`SyncEngine.flushOthers`), since Library and Home show its songs and dates too.
    A new date or group song the server refuses stays on the phone marked Not sent (`SyncState.refusedDates`, `refusedSongs`) until a change of it sends it again or the person deletes it; a date they can delete also once they no longer lead.
    An app from before refusals were kept forgot them, so each launch marks a new date with no first save and nothing waiting (`SyncState.markDatesRefusedEarlier`); a song in that state may also be one typed before its person joined the group, so it is not marked.
    A post whose removal was refused shows in the feed again.
    A song change queued by someone who is no longer a leader is refused the same way; a refused song removal shows the song again in Library.
    A save a song's page makes after the sign-in ended (Edit chart, Edit as text, Song order, removing the song, the person's marks, notes, drawings and settings, the tempo for the team, a date's key, Mark ready) goes to the song's hidden group, as the person it is hidden for, and the question of whose to keep waits there too (`Store.inEndedGroup`).
    Nothing of it shows, or is sent, before the same person signs in again.
    Edit chart and the song editor close with their group when the server ends the sign-in, so the app's root asks "Save your changes?" about the unsaved drafts of the person's songs (`AccountModel.onSignInEnds`, `SaveQuestion`), over Welcome too and once for all of it, with Save and Discard changes; while a set plays or a form is up the question waits.
    What no library can take, such as a removed song of a group the person can no longer add songs to, gets a question of its own after it: it says so and offers Copy and Discard changes, never a Save.
    Everything else typed waits in the app unasked, for the same person to sign in again (ARCHITECTURE.md, "Unsaved work").
    The question names no song and no group, and Save keeps the change in the song's hidden group as above.
    When the song was deleted before the sign-in ended, Save does what it does on the open page: Edit chart's change to a group's song the server held waits in the question whether to bring the song back, and any other work becomes a new song in the library the old one was in (`Store.saveHeld`, `Store.saveAsNew`).
    No page is left to ask about that, so the question itself says that Save makes a new song, before the words for any other page's work (`Store.savesAsNew`, `SaveQuestion.leftMessage`).
    Someone who began as Just me sees no Welcome, but their pages close too, so the question comes over Practice and takes in the work on their own songs.
    The shells are drawn anew on a sign-out (`AppNav.signOuts`): iOS empties no stack while the question comes up over it.
  - A new song's first save carries `clientID`, a key of its own kept until the server answers, because the request can reach the server after the app's 20-second timeout.
    The server answers a repeated key with the song it stored, which another leader may have changed since.
    The phone keeps the words of each send (`FirstSave.sentSongs`), so it knows whether the song was edited on it after that save first left.
    An edited song goes as an ordinary `PUT` on the version the first save made when the answer differs from it, so another leader's change answers 409 and the leader is asked; one nobody edited there takes the answer's words without asking (`Store.applySongSaved`).
    A new song a setlist uses that was removed on the phone before that answer came goes the same way when the answer is still in the library, so it stays archived for the team too.
  - A new Sunday's first save carries a `clientID` the same way.
    The server answers a repeated key with the Sunday it stored.
    Another leader may have changed that copy since, so the phone notes which of the date's words (link, script note, kind, time, place, sets) were edited on it after that save first left (`FirstSave.dateWords`).
    Those go as an ordinary `PATCH` when the answer differs from them, ahead of a publish that waits; the others become the answer's at once, since the setlist goes before the next pull and must not name a set another leader removed (`Store.applyDateSaved`).
  - A change to a date the server holds is a `PATCH` with only the words an edit on this phone changed, which `SyncState.unsentDateWords` keeps until the server has taken them (`SavedState.dateChange`).
    The Edit date form saves everything it shows, so a word another leader changed while it was open goes as the form has it.
    The server leaves a word it is not sent as it is, so a phone that has not read another leader's note or link does not put its old one back.
    The sets go first in a `PATCH` of their own, so a place or a time the server refuses never costs them, and then the other words the team reads at once (kind, time, place).
    The script note and link go last: in one request with them the server would keep the sets from the team until the next publish.
    When the server refuses one of them, its words are dropped, Settings says so at once, and the others still go.
    A publish waiting behind a refused script note or link is taken back, unless the leader wrote it again since (`Store.dateRefused`).
    A set removed and added again before the server heard of it goes as two changes, the fewer sets first (`SyncState.fewestSets`): the server moves a removed set's songs only when it is told of fewer sets.
    A setlist sent before its date's own change takes only the date's new sets along, ahead of itself, so a place or a time the server refuses never costs the setlist (`SyncEngine.sendLineup`).
    A change left waiting by a version that did not keep the words goes whole.
  - A save another leader can make too and the server takes as it comes carries `X-Save-Key`, a key of its own: a change to a date, who has a part on it, its setlist, a publish, a song's key or tempo on it, a change to an event and the group's own roles.
    The phone keeps the whole request with its key until the server answers or refuses it (`SyncState.unanswered`, moved only by `UnansweredSave.after(_:from:)`).
    A 404 that only says the person is out of the group does neither: a save that went before keeps its key, and goes as the same save once they are in the group again.
    When the answer was lost, that request goes first again, as it was and under the same key.
    The roles go under their key too, though not always as they were: where the group's record, read right before, shows another leader changed them, the two lists are joined first.
    A server that knows the key changes nothing and answers with what it holds by now, so what another leader saved in between stays: the phone takes a setlist's songs and an event from that answer, and the next pull brings the rest.
    A key or a tempo that went with that setlist and still waits to go on its own as well is let go where the answer holds another leader's newer one (`SavedState.takeSetlist`).
    A key sent again goes under the name it had: where the answer holds that key and the phone has read a corrected name since, the corrected key goes next, as a change of its own (`SavedState.followKeyName`).
    A change the leader makes again is a new save with a new key; a date's change is new once each word it carries was edited again.
    An event edited again before the answer came goes as one new save, with the words of the change that had none too.
    A server that does not read the header takes the repeat as a new save, which undoes what another leader saved in between (the server side is not verified here).
    A song needs no key, since the server refuses a change on an older version.
    What only one person changes, such as ready marks, settings for a song, drawings, notes, away dates and blocks, carries none and goes again as the phone holds it then.
  - A new church event's first save carries its local id as the `clientID`.
    The server answers a repeated key with the event it holds, which another leader may have changed since.
    The words edited on the phone after that save first left (`FirstSave.eventWords`) go as an ordinary `PATCH` when the answer differs from them; the others take the server's with the pull.
  - A change to a church event the server holds is a `PATCH` with only the words an edit on this phone changed (title, time, place, note; the start and the end go together), which `SyncState.unsentEventWords` keeps until the server has taken or refused them.
    So a phone that has not read another leader's change to the others puts nothing back, as with a date.
    A change left waiting by a version that did not keep the words goes whole.
    When somebody deleted the event first, the server refuses the change (404): the event leaves the phone and Settings says the change was not taken, as with a date.
  - A group that is not open is read before its waiting changes are sent, and the server's lists do not say which key made a row, so its copy of a new song, event or date cannot be told from another leader's.
    While such a first save is not answered, that read takes only the rows the phone knows by id (`SyncState.takeable`), so the new thing stands once; the others come with the next read after the answer.
  - A new group's `POST churches` carries a `clientID` the same way, kept while the same kind and name are asked for, until the group loads, so a server that knows the key can answer a repeat with the group it made; an older server ignores the field (the server side is unverified here).
    When the group was made and only its load failed, Try again loads it without a second request.
  - A date's setlist goes as `PUT sundays/{id}/songs`, each song with the key, tempo and time signature it is planned with, also where they are the song's own at that moment (`LineupEntry.planned`).
    The phone keeps the three as the server sends them for the date (`SavedState.apply`), so a later change of the song in the library moves no planned date.
    A corrected key name, one whose chords stay (`KeyCorrection.steps`), moves the key of every held date, each singer's saved key and the person's own key by the same half steps, so their chords stay too.
    A singer's key set in the same edit stays as it was set, the key they had included, and the editor's rows show the keys the save will write (`SongEditorDraft.keptSingerKeys`).
    The server holds the song's name and each date's key apart, so the phone keeps how far its name is from the server's (`SyncState.keyNameShifts`), sends a date's key as the server names it until the song's save is answered, and then sends each date's key with `PUT …/key`, which publishes nothing and asks nobody to be ready again.
    A leader's phone that reads a correction made elsewhere does the same for the dates the server has not changed, and a member's phone sends only its own person's key (`SavedState+KeyNames.swift`).
    A correction can also arrive in a group that is not open, whose waiting changes go right after: they take the name first (`Store.applyParkedChanges`).
    For a licensed catalog song the server moves the dates' keys and people's own keys itself, in the save that corrects the name.
    An old name a phone still sends looks like a key somebody chose, so every key the app sends on a catalog song says which version of the song it counts from: `songVersion` in `PUT sundays/{id}/songs` (each song), `PUT …/key` and `PUT songs/{id}/prefs` (for `viewKey`), the `version` of the copy that phone holds.
    The server moves such a key by every correction since that version, and keeps one that names no version as it came, as an older app sends it.
    The phone takes names and keys together, so that version is always right: it reads the catalog right before the first key it sends on a catalog song in a round, and when `/changes` brings a key on one or the date list one it does not hold, and asks for both again until the version stays the same (`SyncEngine.readChanges`).
    A key that waits on the phone takes the corrected name there (`SavedState+CatalogKeys.swift`).
    When the catalog cannot be read, the key waits.
    Such a read takes a song's name, chart and version only; which songs are offered changes on a full refresh.
    A name corrected in a group that is not open is read with the rest of that group (`SyncEngine.pullClosedCatalog`), and a date list with a catalog key that phone does not hold waits for it (`Store.applyParkedDates`).
    A save that changes a published setlist leaves an edit waiting on the server until a leader publishes again: members keep reading the earlier setlist, and the phone holds it as `editWaiting` (the Edited badge), read from `firstPublishedAt`, a field every date answer carries, with `publishedAt` empty (PLS-374, PLS-492; a phone in a group with no server makes a draft; the server's side is the backend's TECH-SPEC section 3i).
    An edit that takes out the last song waits the same way, and a leader publishes the empty setlist with Publish changes: the server answers it published, with no songs (`SetlistPhase.after`).
    While the phone still holds the date as published, the save carries `keepPublished: true`: every edit that leaves an edit waiting or a draft has already done so on the phone (`SetlistPhase.keepsPublishedOnSend`), so such a save changes nothing the team may not read yet, and the server keeps the date published.
    It goes when a tempo, a key or a ready mark needs a song's place on the server and the phone does not have it yet.
    A change to a published setlist's sets sends no setlist: the phone and the server each move the songs of a removed set into the last one left (`Lineup.keepInSets`).
    The server refuses the whole save when it names something another leader removed: 404 for a song's place that is gone or a song deleted from the library, 400 for a set that is gone.
    The phone then reads the date and sends the setlist once more, as the leader has it (`SyncEngine.sendLineup`): the last save wins (PRD 6.6 rule 21), so a song another leader took out goes back in, in a place of its own, and a song in a removed set moves to the last one left.
    A song deleted from the library stays out; the server answers 404 for that song by its id.
    When the server refuses the setlist for good, or a song the leader had just added is deleted, a publish waiting behind it is taken back and the setlist says Edited, or Draft before its first publish (`Store.lineupRefused`): the publish would show the team another leader's edit and say this one went with it.
  - A tempo, a key or a ready mark that names a place the server no longer has goes once more to the song's new place, when another leader took the song out and put it back (`SyncEngine.sendToSong`).
    It never puts back a song that was only taken out, since it is no edit of the setlist.
  - A note or a drawing on such a song goes to its new place too, and without a place when the song is out: the server keeps it as a private note of the song then, and so does the phone (`SyncEngine.sendNoteCopies`).
  - Who has a part goes as one list, and the server refuses it whole when it names a member another leader removed (404) or a person who has joined since (400): the phone reads both lists again and sends the parts as they stand now.
  - An edit saved while the setlist says Publishing asks for a publish of its own, behind the edit (`Store.enqueueLast`): the first one may have left already, or reached the server and lost its answer.
    Until the last of them is taken the badge stays Publishing (`SetlistPhase.Event.earlierPublished`).
    A publish whose answer is lost does not go back to the front of the queue while another waits (`Outbox.after`).
    A publish shows the team whatever the server holds, so it also publishes an edit of another leader that waited there.
  - A chart opened from a date's setlist, This Sunday's, a later date's or a passed one's, plays that date's version of the song: its key, tempo, time and note (`Store.lineupSong(_:on:)`, `SongScreen.Setlist`); on iPad a date page in the Sunday columns, which opens over the Schedule in its column (from a band date's Open link, the Earlier list or All earlier dates), opens it in the chart's column beside the page, through the same question about unsaved Edit chart work as This Sunday's songs, and pushes its setlist editor over itself in its own column.
    A leader's key for the team writes that date's key, and Save for team there writes its tempo; a date that has passed offers neither.
    The date page's Remove button (leaders only) calls `Store.removeService` for a coming or a passed date; the date identity machine moves `ended` to `gone`, and the server's `DELETE /churches/{id}/sundays/{id}` accepts any date (the server side is unverified here).
  - Save for team on a chart opened from a date's setlist, a leader's or a member's, changes this phone's copy of that setlist, for their chart and stage view, and sends only the lineup song's tempo, `PUT sundays/{id}/songs/{lineupSongID}/tempo`, which the server takes from a leader or anyone on the date's team. No setlist goes with it, so it takes back nobody's edit (issue #1349).
  - A leader's key for the team (`Store.setLineupKey`) changes this phone's copy of that setlist and sends only the lineup song's key, `PUT sundays/{id}/songs/{lineupSongID}/key`, which the server takes from a leader only and only as `Bb` or `F#m`, not with ♭ or ♯ (`KeyNames.chordPro`).
    No setlist goes with it, so it takes back nobody's edit.
    The date and setlist saves are a leader's, and the server refuses them from a member (PLS-484).
  - On a chart opened from the Library, Save for team changes the song's own tempo, which goes as the song's save, `PUT churches/{id}/songs/{songID}`, and the server takes that from a leader only.
    So the drum panel there offers it only to a leader, a Just me player and anyone on a song of their own; a starter song in a group, like Edit chart, and a parked group's song offer none.
    One rule, `Store.tempoTarget(for:from:)` (`Store/Store+TempoTarget.swift`), says where Save for team writes and whether it shows, from a chart, the drum panel or Tools, and `Store.saveTeamTempo(_:for:from:)` is its only writer (the "team tempo" machine in `ios/PraiseLineup/.architecture.json`).
    A member's changed tempo there stays their practice tempo, which travels with their song preferences and is still there after the next copy of the song from the server (PLS-485).
    On a song of the person's own it changes only their song: the new tempo is saved like any edit of it, with a new `changedAt`, and goes with their own songs (`PUT plus/songs`), never to the group.
    A save of an own song that an older version queued this way is dropped unsent (PLS-487).
  - A song of the leader's own picked in a date's Add from library goes in as the group's copy, the one Add to a group makes (PRD L), and the leader's song stays theirs.
    The own song keeps a link to that copy, by the group's id (`Song.groupCopies`), which follows the copy to its server id and travels with the own songs (`PUT plus/songs`).
    So a later pick in that group plays the same copy, and Add from library lists the copy in the own song's place; a copy the group has removed or archived counts as none, and the next pick makes a new one.
    A setlist that still holds an own song, as an earlier version saved it, has it swapped for the group's copy before the setlist's save (`SyncEngine.sendLineup`), so the own song itself never goes to the group (PLS-517).
    An own song no copy can be made for (no open group, or the copy refused) stays in the setlist on the phone, the server's setlist goes without it, and the next save of the setlist tries the copy again.
  - Save for team in Tools, Metronome, Lineup on a coming date is the same save as on a chart opened from that date (`Store.saveTeamTempo` from `.date(id)`): it sets this Sunday's tempo for the song, for a leader and a member alike, and leaves the song's own tempo as it is (issue #483).
    An earlier date offers none (`TempoTarget.notOffered`).
    A Just me player's Lineup side plays their setlist (`Store.stageSongs(on:)`, what Start stage mode plays), which has no tempos of its own, so its Save for team is the Library chart's (`.library`) and never writes to the sample church's date (issue #948).
    Once the song leaves this Sunday's lineup, neither offers Save for team, and the chart drops its Ready row.
  - Drawn notes (ink) go as song notes, one note a layer (section 9 item 11).
    Typed song notes go the same way (section 9 item 11). Not synced: auto-scroll (device only).
    Nothing about a person's own song goes to the open group's server: its settings, notes and drawings stay with the song (`Store.enqueue(_:forSong:)`).
    A person's chord marks (section 9 item 12) and the chords they added over words of their own chart (PLS-171) travel with their song preferences, as `chordMarks` and `addedChords` on the prefs body (and a person's song progress mark as `progress`, PLS-975: "" is a cleared mark; the server keeps it on the same row, leaves it out of its answer while no device has sent one, and a pull that leaves it out keeps the device's mark), which the server keeps on the person's own prefs row, so they follow them to their other devices and never to anyone else's.
    A save names, in `changed`, the settings the person changed on this phone and the server has not answered yet (`SongPrefs.unsent`, `PrefBody.changed`), and the server writes only those: any other value a phone holds may be older than the one the person set on another device, and would undo it. For each setting the last save wins.
    A named setting that is left out takes its default, and a save that names nothing is not sent. The app's own re-match of the chord marks and added chords after a chart change (`reconcileMarks`) is no choice of the person's, so it counts as found here (`SongPrefs.match`): it goes too, as the whole list, but the group is read right before (`SavedState.readsBeforeNext`), and a list another of the person's devices saved meanwhile goes before it (`SavedState.takePref`).
    Each list stays on the phone with the text of the chart its places are counted on (`MyChords`), which the server's row has no field for. A list the server sends is on the song's chart as it is now when every chord in it stands there, else on an earlier one this phone still knows: the chart it had until then, or the one its own chords were on before they last moved (`SongPrefs.earlierCharts`); each chord goes from that one to the song's chart now by `ChartWordMap` (section 9 item 11).
    When none has them all, the phone shows each where its own chord and words are, keeps the list as it came and sends nothing, so a guess never goes over what another of the person's devices knows (`MyChords.Found`).
    `SongPrefs.lyricsOnly` is nil until the person chooses a view, and the chart then follows their part. The server's `lyricsOnly` is false both then and when they chose to show the chords, so its answer says which in `lyricsOnlyChosen`; a phone takes a false only when it was chosen, or when it held a choice of its own. A server from before that field leaves it out, and a choice to show the chords then does not reach a phone that follows the part.
    A server from before `changed` ignores it: it writes every setting it is sent and resets the ones left out, but keeps its own chord marks, added chords and progress mark, so a save still carries every value, and those three only when they were changed here.
    A store saved before `unsent` covered every setting did not say what was still to go, so the first launch counts it once (`SavedState.countHeldSettings`, marked by `heldSettingsCounted`): every setting but the progress mark for a song whose settings wait to be sent, while those held for any other starter song only count as found, since they may be a Just me player's that were never sent, old, or a signed-out person's. Each group is then read whole once: a found setting gives way to the server's and, where the server has no row for the song, goes with the next save, and a changed starter song that holds one is sent right after that read (`SavedState.applyStarterPrefs`). A progress mark does not count, since it could be lower than the server's.
    Song preferences are one per person and song: the phone keeps one `SongPrefs` per song id for every group (`SavedState.prefs`, not in `GroupRows`), and the server keeps one row per person and song, which `/changes` sends in the song's own group and, for a starter song, in every group the person is in, whichever group saved it last (PLS-634, a change in the backend repository; a server from before it sends a starter song's row only in the group that saved it last).
    Each group still sends from its own queue, so a pull leaves a song's preferences alone while the open group's queue, or the queue of a parked group that is not blocked, still holds them (`SavedState.hasPendingPrefs`), but for chords that only a changed chart moved.
    The bundled starter songs have no server id, so their preferences do not go through a group's queue: a change to one that alters a value the server keeps is marked unsent for the signed-in person, or for the one whose sign-in the server ended (`SavedState.starterPrefsUnsent`, `Sync/Store+StarterPrefs.swift`), every round, also one whose open group is blocked, sends each marked song after the away dates as `PUT me/starter-prefs/{id}` under the app's own id for the song (such as `holy`), and the server keeps one row per person and song for all their groups, which each group's `/changes` sends as `starterPrefs`; a pull leaves a marked song's preferences alone, and the mark clears only when no setting of the song is left to send.
    After a sign-out that keeps the songs, `starterPrefsUnsent` also says whose starter song preferences the phone still holds, with no song in it when nothing waits to be sent; a change made while signed out waits under that name, and goes when that person signs in again, never when somebody else does.
    A server without the route (404) keeps the marks until a full round finds it, like away dates; a refusal drops the change, as a group song's refused change is dropped.
    A change made with no group open (signed in with none, their groups not read yet, or after the server ended the sign-in, when a person who began as Just me keeps the Library) waits under their name and goes in the first round once a group of theirs is open (issue #1554, `docs/state-machines/SongbookSettings.tla`).
    What a Just me player set before anybody signed in on the phone goes to the first account they sign in to (`SavedState.handStarterPrefs`), so the server's older copy does not replace it.
    A starter song a group adopts keeps its preferences under its bundled id as well as the group copy's, since Just me and the person's other groups still show it.
    Past Sundays are not shown while synced.
- **Backend version:** the app sends its version (`CFBundleShortVersionString`) in `X-App-Version` on every request.
  When the server's `MIN_APP_VERSION` is newer, it answers `426` with `{reason, minimumAppVersion}`.
  The sync status then reads "Update the app" (Settings) with a banner on the Sunday screen, not "offline", and keeps it while later rounds run (`SyncStatus` in `Sync/SyncStatus.swift` holds the last outcome apart from the running flag).
  Queued changes stay in the outbox and go up once the app is updated.
- **Slow first request:** after idle time the server takes a few seconds to wake (backend spec section 3).
  The app shows its stored data at once and syncs in the background.

---

## 7. Sign-in and accounts

- Sign in with Apple through AuthenticationServices.
  The app sends Apple's identity token, a random nonce (Apple gets its SHA-256 hex) and the authorization code to `POST /auth/apple`; the server checks the nonce, keeps a token from the code to revoke on account deletion, verifies the token and returns its own session token, kept in the Keychain.
- Sign in with Google (PLS-172), with no Google SDK: `GoogleSignIn` opens Google's page (`accounts.google.com/o/oauth2/v2/auth`) in SwiftUI's web sign-in sheet for the app's iOS client, asking for `openid profile` only, with PKCE (S256) in place of a client secret and the SHA-256 hex of a random nonce, as for Apple.
  Google sends the person back to the client id written backwards (`com.googleusercontent.apps.<id>:/oauthredirect`); the app trades the code at `oauth2.googleapis.com/token` and sends Google's ID token and the nonce string to `POST /auth/google`, which checks the token for the iOS client id and returns a session token like Apple's.
  The server keeps no Google token and no email address; the name comes from the token.
  An Apple sign-in and a Google sign-in are separate accounts until linked in Settings (PLS-265).
  The iOS client id is kept in Infisical (`GOOGLE_IOS_CLIENT_ID`, dev) and written into the git-ignored `ios/Config/Google.local.xcconfig` by `ios/Tools/write_google_config.sh`; a build without it offers Apple alone.
- Every place that signs in (Welcome, Join, Create a church, Start your band, Restore purchase and the Plus sheet) opens one sign-in sheet (`SignInSheet.swift`): Sign in with Apple first, Sign in with Google under it, each in its company's own look, and a note that the two are separate until linked in Settings.
  The device remembers which one it used (`AccountSnapshot.signedInWith`), and Settings says it under Sign out.
  Settings › Sign-ins lets a person link their other sign-in so both open the same account and library; the server responds 409 if a sign-in already opens another account, and the app tells the person so.
  A link that fails says Could not link the sign-in and why (`AccountModel.linkFailure`), on the root view and by the same rules as a delete that fails (below).
  A request whose page closes with the sign-in (the name and Remove photo on Profile, Leave, the calendar link, Join, Create and first run's Try again) that does not go through because the sign-in ended says what it did not do, on the root view (`AccountModel.endedRequest`, `performOnPage`).
  Delete my account for a Google sign-in says that Google lists the app in the person's Google account until they remove it there.
- Profile photo (PLS-569, piece 3): Profile's Choose photo opens SwiftUI's `PhotosPicker` (the system picker, no library permission), the person moves and scales the picture inside a circle (`ProfilePhotoSection.swift`), and Use photo sends the framed square: `ProfilePhotoCrop` draws it at 512 x 512 pixels and writes a JPEG through ImageIO (quality stepping down until it is at most 150 KB), then removes every segment the server refuses (Exif, Photoshop, comments, other application data), keeping the JFIF header and a colour profile.
  `AccountModel.setPhoto` sends it with `PUT /me/photo` (the body is the JPEG, content type `image/jpeg`) and keeps the copy at the `photoVersion` the server answers; `removePhoto` sends `DELETE /me/photo`.
  A teammate's picture is read once per `photoVersion` (`GET churches/{id}/members/{userID}/photo`), and the person's own, when another device set it, with `GET /me/photo`; `ProfilePhotos` downloads them one after another in the background after each member list, so sign-in and the sync round never wait on them, fetches them past the phone's web cache (`.reloadIgnoringLocalCacheData`), so a changed picture never comes back as the old bytes, keeps them in `Application Support/PraiseLineup/ProfilePhotos` as `<userID>-<version>.jpg` and shows them offline, and drops a download that lands after an erase; while a newer version downloads, the picture the phone holds at an older version stays, so a teammate never flips back to initials; at the end of each pass it deletes the kept picture of anyone in none of the person's groups (the open group, the parked groups and the person themselves), so a member who left does not stay on the phone; the server leaves `photoVersion` out for a blocked member, and the app shows initials for a member the person has blocked as soon as the block is saved on the phone, before the next member list.
  `PLAvatar` shows a photo by account wherever the screen knows the member (the person's own, the Members list, a date's parts and their picker, the feed and the Sunday screen's team), so two members who share a name each show their own (PLS-587), or, where it knows only a name, for a name that exactly one member of the open group has; never for a member the person has blocked; stage mode, the widget, the Live Activity and notifications keep initials or none.
  Sign-out and account deletion, either choice, erase the folder.
- Email one-time codes come with Android (backend spec section 9).
  Apple and Google are enough for iPhone and iPad.
- Onboarding: create a church or join with a link or 6-character code; confirm age 16 or older (PRD Q6).
  From piece 1, How will you play? offers Just me with no sign-in, a band, a church team, or join; only starting or joining a group (or buying Plus) signs in and asks the age (section 22).
- Sign out and Delete my account each ask what stays: keep songs (own songs, setlist and settings stay; every group's songs, dates and feed leave, with the settings, saved versions, drawings and typed notes the person made for those songs) or erase (clears the local store and the Keychain, App Store rule 5.1.1(v), source 6).
  Delete also calls `DELETE /me` to remove the person and revoke their Apple sign-in on the server (source 6); a group where they are the only member is deleted with its songs, and the delete dialog says so (the server side is unverified here).
  A delete that fails says Could not delete your account and why (`AccountModel.deleteFailure`).
  The root view shows it, over whatever page is up, since a 401 also signs the person out and closes the page that asked; it waits while a set plays or a form is open.
  It is also shown when the sign-in ended while the delete was on its way, as by a sync round, unless somebody has signed in since.
  The settings that stay include the Songbook switch and those for the starter songs, which are no group's; they leave the phone when somebody else signs in (`Store.startSession`).
  Sign out has the server end the session with `DELETE me/session`, once this phone's push unregister is through (section 11); a session the server is never told of, as when the app is closed first, runs out on its own.
  An answer to a request whose sign-in has left the phone by then, a refusal included, is dropped (`APIClient`, `SignInChanged`), and a sync round writes no group's rows after its sign-in changed (`GroupScope`), so nothing of one person reaches the next or signs them out.
  Just me players with nobody signed in have Start over, which erases the device and shows Welcome again.
  Erasing (Start over, or erase on sign-out or delete; `Store.wipe`) leaves none of the person's choices on the device, as the Start over question and the privacy page say.
  The store first deletes `church.json`, so that a phone with no free space, which refuses to write the emptied store over the old file, keeps no copy of it, then the copies of an unreadable one it kept aside (`Store.eraseFiles`, section 6); the next launch finds no file and starts a new store, and the first change after the erase writes one again.
  The store forgets what Listen keeps outside it: every key `DeviceKeys` lists (each song's picks, pasted link and version chosen last, each date's Apple Music playlist, and the recording tempos and recordings ReccoBeats answered); a starter song has the same id on every start, so a pick kept under it would otherwise come back after Start over.
  Then `Store.onWiped` runs `DeviceErase` (`App/DeviceErase.swift`), where every owner below forgets its own.
  Since a phone with no free space may refuse the new ones, it deletes the three lists other parts of the phone read from the app group, `this-sunday.json` (the widget), `add-to.json` (the share panel) and `reminder-songs.json` (the day-before reminder), and asks WidgetKit to reload; the app writes them again from the erased store when there is room, and without them each reader shows what it shows before the app has written any.
  A group can leave the phone with no erase: a sign-out or a deleted account that keeps the songs, a sign-in the server ended, a leave or a removal.
  `AppGroupLists` (`App/DeviceErase.swift`) follows the store's groups and then deletes the three lists too, before it writes them again without the group, so a phone with no free space keeps none that names it.
  `Store.save` sees who left, takes their marks off (section 6), forgets what the person made of songs that are not on the phone any more, and runs `Store.onLeft` before it writes the file.
  `DeviceErase.forget(allBut:)` then forgets what is kept outside the store for a song, a date or a group the phone does not hold: Listen's picks and playlists (`DeviceKeys.forget`), the chord timings, the charts opened last, the share panel's last pick, and the pictures of people in none of the groups that stay.
  The recordings and tempos the finder looked up go whole, since they are kept by title and are looked up again when wanted, and so do the three lists and the web answers.
  What belongs to the person's own songs and the starter songs stays.
  A group whose person's sign-in the server ended has not left: it waits for that person, shown nowhere, and leaves when somebody else signs in.
  A launch that finds a person signed in to the store and no sign-in kept for them ends it the same way (`AccountModel.endLostSignIn`), as after a phone with no free space could not save that it ended.
  A web page the app or the share panel reads is opened with a store that keeps nothing (`SharedPageWebView`); what earlier builds kept, the site's cookies among it, goes once at the first launch and on an erase, and the share panel's own at its first opening.
  A pasted PDF's copy is deleted by its import, and one whose import never ended at the next launch and on an erase (`PastedClipboard.removeLeftCopies`).
  `DeviceErase.follow` joins all this to the store at launch, and takes the app group's lists away when that launch finished a leave or shows a sign-in the server ended.
  Each owner then puts back what a new install starts with, on screen at once and in what is kept: the chord timing file and the charts opened last; the display settings (My part, appearance, stage look, light theme and the app icon it names, smallest text size, the side Edit chart opened on last, the diagram instrument); the metronome's sound and volume; the tuner's instrument, tuning, reference pitch and sound; the muted push kinds, which the push registration hears when there is one, and the push token; the Stage Focus state the app kept (iOS hands over the filter's own choices again when the Focus next turns on or off); the Calendar switch, whose services still to come leave the person's calendar while past ones stay as their record (without Calendar access the ones to come are owed until access is back, as when the switch is turned off); the Spotify sign-in in the Keychain, after the recording playing from it stops; the app owner, the switches kept for offline use and the announcements closed; Today's practice's log, weekly goal and daily reminder (`PracticeModel.forget`; with the reminder off, the reminders already planned are removed); the share panel's last Add to pick in the app group, and the songs saved there that the app had not taken in yet; the web answers iOS kept (`URLCache.shared`, where an earlier version's lookups left song titles); and the anonymous analytics number and session, so later signals count as a new install's.
  An answer still on its way at the erase is not kept either: a recording's lookup, its tempo and a date's playlist write through `SinceErase`, which drops a write begun before the erase; the chord timer keeps no timing nobody wants; and a Spotify sign-in or token refresh that ends after the disconnect stores nothing.
  The app's requests to its server and to the music services use a session that keeps no answers (`URLSession.keepingNoAnswers`).
  Kept on purpose: crash and hang reports waiting to go (anonymous, section 14), the marker that the one-time play-along cleanup ran, and the marker that a stage Live Activity may still show.

---

## 8. Audio

**Metronome**

- An AVAudioEngine graph with a player node fed pre-rendered click buffers, scheduled ahead on the audio clock, not on timers.
  `ClickPlayer` tops the next 0.35 s of beats up every 0.1 s on a queue of its own, never the main thread: a node drops a buffer it is given after its time, and the main thread can be held longer than that (PLS-825, a held main thread lost the count-in's second stick).
  It measures that lead on the nodes' render time, not the speaker's, so a route with a long output latency does not shorten it.
- Accent patterns per time signature; count-in of 1 or 2 bars; a tempo map that follows the lineup order.
- **Sounds:** a Sound choice kept on each phone (not synced): the new click (the default), a drum beat (kick, snare, hi-hat) or a soft drum beat (kick, side stick, shaker), with a volume slider beside it.
  Every sound is made in code (`DrumKit`), so nothing is licensed or shipped as audio.
  The drum beats play eighth notes in 2/4, 3/4 and 4/4 and ignore a song's subdivision and feel lines.
  Every sound counts in with drumsticks, one bar of the song's meter with the first stick louder, and the player places beat 0 after all its nodes have started so count 1 is never dropped.
  The drummer's stage panel always plays the click.
- **Counting the tempo:** it counts the note under the line, the quarter in 4/4, 3/4 and 2/4 and the half note in 2/2 and 3/2, so a hymn in 2/2 sits near 50 and not at 100.
- **Counting 6/8:** the tempo counts the dotted quarter, two big beats a bar each split into three eighth notes; the beat lights stay six, with 1 and 4 drawn larger.
- **Voices:** one player node plays one buffer at a time (a later hit replaces a ringing one), so each voice has its own pair of nodes, started together at one host time; the offline test compares the rendered mix with the hits added up at their scheduled samples.
- The background audio mode keeps it running when locked.
  Worship Drummer plans the same behaviour (source 7).
- **On every song screen** (PRD 6.1 C): one shared metronome service plays while the chart stays on screen.
  It posts each beat's audio time to the UI, which flashes the beat lights on the display frame nearest that time, so the lights match the sound, not a timer (Inference).
- **Practice tempo:** a personal tempo per song, stored in the member's song preferences; the lineup's tempo stays the team's.
- **Auto-scroll:** while the click plays, the chart scrolls at the member's speed for that song (lines per minute), paused by a tap (the Auto-scroll pill then shows off, and pressing it follows again).
  It does not need to know where each chord falls.
  **Chart follow (PLS-400):** `ChartFollow` is the one value that decides whether the chart moves while the click plays, never while a recording plays in Listen (modes still, counting in, by chord, by time, held, off), from the click, the pill, a drag, a tap, a page swipe, drawing, the click's clock and the lit chord.
  A gap of more than half a second between clock ticks counts as no time passed, so the chart does not jump when the pill comes back on.
- **Chord lights on the beat (PRD 6.3, Q16; built):** beats per chord are entered once in the song editor ("Beats per chord", a menu on each chord of each chart line) and saved in the chart as `{x_beats: 4 2 2}` under the line, one number per chord in order (`ChartLineModel.beats`; ChordPro leaves `x_` directives to the app, so other apps skip it).
  A line whose beats no longer match its chords (a chord added or removed since) is ignored and plays the guess from its words (below).
  Edit chart settles a line's beats in the same edit (`ChartEditSession.beatsNoLongerFit`): changing a line's chords in number or order removes its `{x_beats}` line, a chord renamed in place keeps it.
  Next or Previous on the song page restarts a playing click at the new song's tempo and time with no count-in, as stage mode does.
  A first tap of tap tempo only starts the window (`MetronomeEngine.tap` returns nil), so no screen saves a tempo from it.
  Bar rows ("| C / / / |") need nothing entered: their held beats are the beats, and a bar with fewer slots than beats shares the bar between its chords, the last taking what is left.
  A `{x_beats}` line under a bar row (one number per struck chord, bar lines and holds not counted) overrides those slots, and a bar row with no bar lines held only with dashes ("B – Ema9 –") is one box a bar, while slashes still hold a beat (PLS-706 part 1).
  A sung line with no chord adds its length (`BeatGuess.beats(ofChordlessLine:)`, syllables to whole bars) to the chord before it, as a bar row's held beats do; when that chord belongs to an earlier section it sounds on in a new entry, so a repeat of that section keeps its own length, and after a repeat the time plays with no chord (`ChordTimeline.hold`).
  `ChordPro.beatsRange` is 1 to 256 beats.
  `ChordTimeline` lays the chart's chords out in song order (repeats keep their time).
  **Guessed beats (PLS-489):** a chord line with no beats entered is guessed by `BeatGuess` from its words: one beat per English syllable (vowel groups, less a silent final e or -ed), the line scaled to whole bars of the song's time signature (at least a half bar a chord; a bar of an odd number of beats has no half), the beats split in half bars between the chords by the syllables under and after each, largest remainder first with ties to the chord with fewer syllables; a chord-only line plays a bar a chord.
  So every song with chords has a timeline, the 409 starter songs included.
  The song editor's "Beats per chord" card shows the guess in the chord chips (plain, not yet entered) for the person to correct with a tap; setting one chord writes the line's `{x_beats}`, keeping the guess for its other chords, and Clear goes back to the guess.
  The guess is never saved to the chart.
  While the click plays, the song page reads `MetronomeEngine.songBeat(for:)` (the audio clock's step, less the count-in, in beat lights) about 30 times a second, lights the chord sounding on the chart (`PLChordChart.lit`, an accent pill; VoiceOver reads "playing now") only while the song's chord light is on (below), and follows it: a scrolling chart scrolls its line into the top part of the page, a paged chart turns to its page.
  The time-based auto-scroll leaves such a song alone; the Auto-scroll pill switches this chord light and follow on and off.
  **Light on by default (PLS-706 part 5):** the light is on by itself for a song where at least three in four chord lines have beats the chart holds (typed, timed from a recording, or a bar row: `ChordTimeline.isTimed`; timing leaves the last chord it times, and any line the recording does not reach, guessed by `BeatGuess`) and off for one the app mostly guesses, because a guess does not match how the song is played.
  The person's own choice, kept on the device as `SongPrefs.light` (nil until the pill is pressed), wins over that default; a song whose Auto-scroll was switched on before the choice existed stays on (`SongPrefs.lightOn(timed:)`).
  **Catch up (PLS-706 part 4):** while the click plays with the light on, a tap on a section's name (`PLChordChart.onSectionTap`, in place of its note tap) moves the light to that section's first beat (`ChordTimeline.sectionStarts`) at the next bar of the click (`ChordCatchUp`, kept by the song page and cleared where the click starts over: a new start, Next or Previous, or a chart change, not an interruption that resumes it; a tap also resumes the follow a chart tap holds).
  The click and the band do not move; a section a repeat folded away, or one with no chord, has no name to tap or does nothing.
  A finger on the chart, drawing, a tap, or a swipe to another page holds it (a swipe until the chord reaches the page shown).
  A drummer has no pill: the chart always follows the chords, and a tap does not hold it; a chord lights for a drummer only on a song whose light is on.
  **The recording never moves the light (PLS-786):** the light follows only the click.
  A streamed recording from Spotify or Apple Music never lights a chord or moves the chart: syncing a recording with lyrics is against Spotify's developer policy III.6 and Apple's DPLA 3.3.6(D), and the click sounding over a Spotify recording is against Spotify's III.7.
  So the song page has no Chord light button on the Listen strip, and `RecordingSession.handle(.clickSounds)` (sent by `RootView` whenever any click sounds while a recording sounds, in either order, from the song page, Tools or stage mode) pauses a recording that plays and stops one still starting; Play on the recording's bar picks it up where it paused.
  A tap on a section's name catches the light up only while the click plays.
  The backing band reads the same timeline (below); stage mode is not wired to the beats.
  **Click owner (PLS-374):** a running click names its owner (`ClickOwner`: Tools, a song page, or stage mode, none carrying a song because the live song changes under them; `ClickState.after(_:)` is the one function every start and every screen's stop goes through), and each screen shows, follows and stops only its own click through `isPlaying(for:)` and `songBeat(for:)`.
  A click started in Tools stops when you leave Tools, as the song page's click does when you leave the page.
  **Tools metronome (`Tools/MetronomeWalk.swift`):** `MetronomeWalk.handle` is the one function every move of the Tools metronome goes through (listed in `ios/PraiseLineup/.architecture.json`).
  It holds the loaded song of one date's lineup by id, never by position: a sync that removes the loaded song gives way to its neighbour, and a playing click restarts only when the shown song, its tempo or its time changes (a reorder alone adds no count-in), as stage mode does; a lineup left empty stops the click and the panel says Free plays any tempo.
  `AppNav` holds the walk and whether Tools shows the Metronome or the Tuner (`ToolsPlace`), not `ToolsScreen` and not a shell, so switching to the Tuner and back, leaving Tools and coming back, or turning a large iPhone keeps the loaded song, the side and the Metronome or Tuner: an iPad's detail column builds Tools again on each sidebar pick.
  **Opening side (PLS-888 piece 1):** the page sends `.opened(hasSongs:)` each time it appears: it opens on Free (72 BPM, 4/4) when the next date has no songs on this phone, when there is no date, or for a Just me player (whose This Sunday holds only the sample hymns), and on the Lineup side otherwise.
  Once the person picks a side or starts the click (`.chose`, `.started`) that side stays while the app runs, and a sync never moves the side while the page shows.
  **Past lineups (PLS-888 piece 2):** the switch reads Lineup | Free; `MetronomeDateRow` shows the date that plays and Change opens `MetronomeLineupChooser` (Choose a lineup: `store.lineupDates()` first per group, then `store.earlierDates()` by month, in `LineupDateRow`s, a date with no songs greyed except the open group's next date, which stays pickable as the way back).
  `.dateChosen(id)` (nil is the open group's next date, so a group's next date follows the schedule, once its group is open; any other date goes by its id) loads that date's first song and restarts a playing click; a date of another group opens the group first (`Store.open(group:)`) and fetches its news (`AccountModel.refresh`), as Home does; picking the date already shown and held changes nothing.
  Change shows only for a person in a group (not signed out or Just me).
  The date's songs come from `lineupSongs(for:)`, so its own tempo and time play, with the person's practice tempo on top; Save for team goes through `tempoTarget(for:from: .date(id))`.
  Nothing is written for the team and nothing needs the network.
  A picked date that left the schedule falls back to the next date.
- **Chord timing by the phone itself (PLS-706 part 2, PLS-767; on for everyone since 0.6.0):** each phone times a song's chords from its recording with no button and nothing written into the team's chart: when the song shows on the song page, and ahead of time for the next lineup's songs (`RootView`), for signed-in and signed-out people alike, when the song has a recording: this device's Apple Music pick in Listen (not its sing-along version; a Spotify pick is passed over, PLS-1065, as Spotify's Developer Terms IV.2.5 and Developer Policy III.5 and III.9 keep its data from other services), else the first Spotify or Apple Music link on the lineup's entry for the song, else ReccoBeats' search by title and the song's first performer skipping live, acoustic and instrumental versions (`RecordingFinder`, PLS-767 part 4; a song with no artist and no link is not timed; the answer or a miss is kept on the phone, a miss for a day).
  It is worked out on the library's version of the song, so a lineup's key or tempo does not time it twice.
  `ChordTimer` asks LRCLIB (`LRCLib.request`: `GET https://lrclib.net/api/search?track_name=&artist_name=`, nothing else sent, no key) and takes the best song whose title is the recording's with timed lyrics, preferring the same first performer and, the closest length (an Apple Music pick carries it).
  `ChordTiming.plan` then fits the chart on the phone: `TimedLyrics` reads the LRC (`[mm:ss.xx]` stamps, several stamps on a line, `[offset:ms]`) and guesses each word's second by spreading a line's words over its syllables, at the recording's own pace (the middle of each line's gap per syllable, 0.25 to 0.9 s; 0.42 s when under three lines tell), a line followed by a long gap not stretched over it;
    - the chart's sung words are matched to them (`CollectionDifference`, a word counts only inside a run of three matching words) which gives each chord's second;
    - the bar grid is fitted to the seconds the recording says exactly (the first word of each lyric line) at the chart's tempo or one within 2% of it (a tempo wins over the chart's only with at least two more such words on the grid, and the plan is refused when under 75% of them are within half a beat of a bar line or half bar; the bar lines go where most of these words are within a beat of one, and when that plan is refused they are tried where the words come closest to a bar line or half bar (PLS-776: a recording that sings a later verse a half bar off the grid of the first verse and the chorus can pull the first placing toward that verse, which leaves the other lines at the edge of the half beat); that second placing is kept only when at least 75% of the steps from one such word to the next are whole bars, because it also fits lines a wrong tempo spaces an odd number of half bars apart (16-beat lines at 117 BPM are 14 beats apart at 102), and it comes second because a song whose lyric lines are short, a bar and a half apart, does not step in whole bars; the window is small because lines about 8 s apart also fit a grid every 12% of tempo, so a chart near none of them is left as built (`ChordTimingMachine.Reason.noMatch`, no message), and one within 2% of another grid's tempo is fitted to that grid; the far-tempo guard and the 75% rule are the guards);
    - a chart whose matched chords already have those beats (already timed by hand) is left as built with its own reason (`alreadyTimed`), not as one the recording does not match;
    - each chord starts on the nearest bar line or half bar (an even beat in 4/4) and must start after the one before it;
    - a line or intro row whose `{x_beats}` already fit its chords is left as it is (typed beats win; Clear the line to time it again);
    - a chord's beats are the gap to the next timed chord, less what its own sung line's holds and the chords between them play as they are (a gap under one beat or over 16 bars leaves the chord as it was);
    - bar rows before the first sung chord (the intro) are played over until it (PLS-706 part 3): when the bars before it come to a whole number of times the rows' length, within half a bar (a first chord falls a pickup after its bar line), the plan puts the intro in the play order that many times (`{x_order: Intro; Intro; Intro; Verse 1; ...}`), the first sung chord taking the difference so the chords after it stay where the recording has them, and when they do not (or the chart cannot be named in an order, or the first sung chord would be left under one beat once it takes the difference) it stretches the rows in whole bars to fill them.
  A chart that already has an order it fits is timed as that order plays it: its intro rows and repeats are left as they are, and the first timed chord, when the order plays any row again before it, takes the difference between where the recording starts it and where the click does, within half a bar and keeping a beat, so timing again after a chord edit keeps the chords after it where the recording has them.
  A section such an order plays again is found where the recording sings it again, as a repeat is, and when the order plays it after the section the recording sings it after (PLS-777), its words are read once and the timed chord before the replay is held up to the bar line or half bar the recording starts it on, as the first timing held it (a hold under one beat or over 16 bars leaves the chord as it was); a replay the recording does not sing there leaves the chord before it as it is, a later time the order does not play there is read as sung words again, and the order itself is never rewritten.
  The plan is nil when fewer than three chords, or under a third of the chart's, got a second.
  `ChordFit.outcome` returns the plan as a `ChordTimingMachine.Timing` (the lines' beats, the play order, the tempo the beats were counted at), which the song page writes into a copy of the chart text only to build its timeline (`Timing.apply`); the chart's text, the song and the sync payload are never changed.
  `ChordTimingMachine.handle` is the one place the queue moves: one song at a time, a shown song before one that is only coming, a key (song, a hash of the chart's text, beats a bar and tempo, the recording pick, and `ChordTimingMachine.method`) answered once, a chart that was not timed or was timed without the tempo asked again a day after it was reached (`ChordTimingStore.Entry.askAgain`, which the machine holds in its settled phase) when the song is next shown or is on the next lineup, so an app kept open asks again as a relaunch does, a failed lyrics lookup kept as nothing and asked again when the song is next shown or is on the next lineup, a failed tempo lookup (ReccoBeats unreadable, as against a miss) timing the chart at its own tempo and keeping that for a day only (`ChordTimingStore.Entry.withoutTempo`), so the phone has it with no connection and asks the tempo again after the day, and a late answer for a key that is not running dropped; erasing the phone, or a group or a person leaving it (`forgotten`, from `DeviceErase`), forgets every key and answer, and a run under way then keeps the one place to run until it answers, its answer counting (and kept) only when its song was wanted again since; it is listed in `ios/PraiseLineup/.architecture.json`.
  `ChordTimingStore` keeps each song's newest key and what it came to in one file in the app's caches (never synced, deleted when the phone is erased, and without the songs that leave with a group or a person; it holds beats and orders, not lyrics): a timing for good, a chart that was not timed for a day, and with no connection the kept answer is used.
  Beats typed into a chart win (`ChordTiming.plan` leaves those lines alone, and a chart with every line typed is left as it is), and the light turns on where a timing exists because the timeline of the timed chart is timed (`ChordTimeline.isTimed`).
  **Play order (PLS-706 part 3):** a section the chart writes once that the recording sings again (a later stretch where three words in a row match the section's start and 70% of its words follow in order; the section needs at least eight words, a label, no other section with at least 70% of the same words, and no repeat of its own) is read once, from its first time, and its later times go into the chart's play order, right after the last section sung before it.
  The order is the directive `{x_order: Verse 1; Chorus; Chorus}` that other apps skip (`ChordPro.settingOrder`, written after the beats, into the copy of the chart text the timeline reads, never into the saved chart); the chart is drawn as written, and only the timeline plays the order, so the click and the band backing both do (`ChartSectionModel` `playing(in:)`, which ignores an order that no longer fits the chart: an unknown name, a section it leaves out).
  The fit treats such an order as none (`ChartSectionModel` `fitting(_:)`, PLS-779): the plan is made as for a chart with no order, the recording's order is written over the old line, and the line is taken away when the recording sings the chart as written.
  A chart whose sections cannot all be named (a section with no label, a label two sections share, one with a count such as `Intro (2x)`, or one an order line cannot hold as one name: a `;` in it, or spaces at its ends) or that already has an order it fits gets none written.
  The chord before the repeat is held up to the bar line or half bar the recording starts it on, which also times a chord the repeat follows; a repeat is dropped, its words are read as sung words again and the plan is made again without it, when what the recording sings next is not where the repeat's length (as the beats now make it) would put it, within half a bar, or when the chord before it would be held over 16 bars.
  A section sung a third time in part, a stretch the chart has no section for and a section the chart already repeats or has a twin of are left as they are.
  **Sections in the recording's order (PLS-775):** a chart whose sections the recording first sings in another order than it writes them (both verses written before the one chorus and sung Verse 1, Chorus, Verse 2, Chorus, or the chorus written first) is timed in the recording's order (`ChordTiming.sungOrder`): each section with at least eight words and no twin is placed at its first sung time, found as a repeat is; a section its words cannot place (an intro row, a short section, one with a twin) is played right before the next placed section written after it, those before the first placed one staying first; the words are matched, the grid fitted and repeats found in that order, and the order is written even when nothing is sung twice.
  A section of eight words or more the recording does not sing, or two first times that overlap by more than two words, leaves the chart's own order.
  A chart that already has an order is timed in the order that first plays its sections (`ChartSectionModel.firstPlayed(in:)`).
  A chart whose words differ from the recording matches less, and a song with no timed lyrics, no match or no connection is left as built with its light as before.
  **At the recording's tempo (PLS-767 part 2):** when the recording's tempo is known (`RecordingTempo`, rounded to a whole BPM because the fitter is touchy at the edge), `RecordingPace.choose` takes the half, whole or double of it nearest the chart's tempo and times at that, in the phone's own timing (`ChordFit`).
  A chart more than 25% from that nearest tempo is not timed: the chart is left untimed, and a person who may change the chart reads both tempos in Edit chart (`ChordTimingMachine.Reason.farTempo`, a standing note from `SongTempoNote`, the Edit chart rule `ChartEditSession.allows(.seeTempo)`).
  A chart with no tempo is timed at the recording's as given; with no recording tempo, or a failed lookup, the chart is timed at its own, as before.
  **Terms (PLS-767):** the app takes no audio from Spotify or Apple Music and measures none; the tempo comes from ReccoBeats (`docs/SERVICES.md`), and the light never follows playback, because Spotify's and Apple's "synchronize" clauses do not allow it (PLS-781, PLS-786).
  LRCLIB and ReccoBeats see the device's network address on each call, as any web service does.
  Review notes: a song with a recording (picked from Apple Music in Listen, linked on the lineup or found by ReccoBeats' search) times itself, its chord light follows only the click and never a recording, and the click pauses a recording that plays; Edit chart, For everyone shows a tempo note only on a chart whose tempo is far from the recording's; nothing is saved by it.

**Tuner**

- Microphone input tap at 44.1 or 48 kHz, YIN pitch detection on 2,048-sample windows taken every 512 samples (4,096 for a bass tuning whose lowest string is under 60 Hz), measured against the string (Tighten or Loosen).
  The search is limited to a fifth either side of the chosen tuning's strings, and YIN's dip threshold is 0.2 (`WindowListener`), measured on the acoustic guitar fixtures.
- **Tunings, instruments and reference pitch (`Tunings.swift`):** a fixed catalog (guitar: Standard, Drop D, Half step down, Whole step down, DADGAD, Open D, Open G; bass 4: Standard, Drop D, Half step down; bass 5: Standard; ukulele: Standard (high G), Low G).
  `TunerKind` is a row of the picker (acoustic guitar, electric guitar, bass 4, bass 5, ukulele, Chromatic): acoustic and electric guitar share the `.guitar` strings and tunings and differ in their `HeadstockLayout` (3+3 or 6 in line; a bass 4 or 5 in line; a ukulele 2+2).
  Chromatic is a `Tuning` with no strings: the search is 60 to 1,300 Hz and a reading's cents are against the nearest note (`StringReading.midi`).
  `Tuner(kind:tuning:referenceA:)` takes them; `Tuner.restored()` starts on the kept `TunerChoice` (`UserDefaults` keys `tunerKind`, `tunerTuning`, written only by the picker's `Tuner.choose`), and `adoptPart(_:)` starts on what My part plays while nothing is kept (guitar, bass 4 or ukulele; anything else the acoustic guitar).
  A4 is a setting from 430 to 450 Hz (`TunerReference`, key `tunerReferenceA`, 440 when unset).
  A UI test launch reads its own UserDefaults suite (`DataRoot`), so the tuner starts on the acoustic guitar whatever an earlier UI test picked.
- **Note follower (`NoteFollower`, in `ios/Packages/.architecture.json`):** YIN reads a damped low string as its 3rd harmonic and a firm pluck sharp at its start, so a reading is not taken at face value.
  A pluck (the newest 512 samples more than 2.5 times louder than the window before) starts a note; three readings that agree within 30 cents after the first 40 ms settle it; a reading within 30 cents of the note's current pitch moves the note with it, so a peg turned while the string rings is followed; readings at 2, 3, 4 or 1.5 times its pitch keep the string without moving its number, unless the ring has grown louder again: a string only dies away once it has settled, swelling at most about 3 dB as its polarisations beat, so a clear window 1.5 times (3.5 dB) as loud as the quietest clear one since the note settled is another string coming in, even when the two together are louder than the note ever was (the high E is 3 times the A and 4 times the low E).
  For the next 40 clear windows from the first such window (about 0.45 s, the time a string coming in over a ringing one takes to be read at its own pitch) a harmonic reading counts as a new pitch; then harmonics keep the note again and the quietest level starts again from where the ring has got to, so the swells of a string's own beating, or of the same string plucked again, never start another arrival (a longer arrival read a re-plucked beating low E as B).
  A string that took over that way rings over the one it took over from, and the detector soon reads their common period, 1/2, 1/3 or 1/4 of the new note: for half a second after the takeover such a reading keeps the new note too, unless the ring grows louder again or a pluck starts a new note, and after that the old string, if it alone rings on, takes over again after four steady readings; another string takes over only at the next pluck or after four steady readings of a new pitch while the window is over a quarter of the note's peak.
  The number shown is the middle of the last five readings of the note's own pitch, and it is kept (`isHeld`) through silence until the next pluck, or until ten seconds (`Tuner.quietSeconds`) pass with no window reading the note's own pitch, when `Tuner` clears the number, the trail and the target and waits for a string again (PLS-883).
  `PitchDetector` returns no pitch when its dip is still falling at the longest lag searched (a hum under the lowest string), which used to read as the search range's lower end, 701 cents under the low E. Only a window that read the note's own pitch (`evidence` is `measured`) advances the half-second in-tune hold, so a kept number never becomes in tune, and a window where no reading could be taken (under the clear line, held, or a pluck not yet settled) starts the half second again without ending an in-tune string.
  A flat A read at 1.5 times its pitch cannot be told from a low E read at 2 times: the follower settles on what the string would have to be for the nearest string, so it needs the fundamental read once.
- **Room floor (`RoomFloor`):** a window counts as sound only above a floor learned from the room (the quietest quarter second of ten seconds of room, 8 dB over it, seeded at about -66 dBFS plus 8 dB and never under about -70 dBFS; only windows that find no pitch and come two seconds after the last one that did teach it, so a string tuned again and again is never taken for the room), and a reading is taken only above 14 dB over the room.
  The in-tune rule (within 4 cents for half a second) and the ring that closes over it read the follower's number; the 4 cents and half a second are unchanged, but only windows that took a reading advance the hold, a gap restarts it, and a change of shown string clears it.
- **The reading that stays (`TunerDisplay`, `TunerTool`; PLS-844 piece 2):** `Tuner.display` holds what the page draws beside the needle: the cents in whole numbers, changed at most 6 times a second (a new value waits until a sixth of a second after the last change and is shown by the next window, measured or not, so a note that ends right after a change still holds its last measurement; the first measurement after a string starts shows at once; the words under the number are built from the shown number), and the pitch trail, the last 4 seconds of measured readings.
  Only windows that measured the string's own pitch (`FollowedNote.Evidence.measured`) feed it, so a number kept from an earlier window and the time in a gap add nothing.
  When the string goes quiet (`isHeld`, latched by the Tuner: it ends only when a pluck starts a new note or the string's own pitch is measured again, not when a window is merely above the room floor) the number, the trail, the meter and the words stay exactly as they were under a "Last reading" tag, with no timer; only the note letter, the meter's marker and the trail fade to 55%, while the number, the words and the Flat and Sharp labels stay at full strength so they stay readable; they end at the next pluck, a tapped string (or Auto), a tuning or A4 change, leaving the Tuner page, or after ten seconds with no new reading of the note's own pitch (`display` starts again with the string: a change of shown string clears it).
  The number sits in a fixed place beside the note in tabular figures, is never animated (no fade or slide, Reduce Motion or not), and is hidden from VoiceOver, which reads the status line (`TunerWords`), made from the tuner's once-a-second `spoken` reading while a string is tuned and begun with "Last reading" while held (the tag is hidden from VoiceOver); the meter's marker no longer carries the number.
  The trail draws whole at every change and is hidden from VoiceOver.
  `-plState tuner=demo`, `demo-held` and `demo-intune` show the live, held and in-tune screens with a 4-second trail without the microphone, on the second string of the chosen tuning; `demo-strum` shows the strum check with a result.
  Design: `design-system/delivered/components/music/tuner-finish.card.html`, and `tuner.card.html` beside it for the picker and the strum check.
- **The round (`Domain/TuningRound.swift`, `tuning round` in `ios/Packages/.architecture.json`):** `TuningRound` holds which strings are done, which one finishes now and which one is called next; `handle(_:)` is its one function and returns what the tuner has to do (`listenToAll`, `hold`, `finished`).
  `TunerEar` turns what the tuner shows into the round's readings; every time in it is read from the trail, because a page sees only the last of the windows a batch brings.
  In tune stays `InTuneHold`'s rule; a tick goes after half a second of readings past its window and margin.
  After a finish the round has the tuner listen for all strings, and holds it to the next string only once a pitch more than `sameStringCents` from the finished string is heard, counting its 1.5, 2, 3 and 4 times as that string.
  The next string of Drop D, DADGAD, Open D, Open G and a bass in Drop D can lie at such a multiple, so one there counts as the next string after a new pluck, which the note follower finds by its jump in loudness (`Tuner.plucks`).
  The same jump finds a finished string played again over its own ring, which keeps its tick and shows In tune.
  The round starts again with another instrument or tuning and with the end of the tuner's session (`Tuner.sessionsEnded`), stage mode over the page included.
  The next string is the first without a tick after the finished one, round again from the first string.
  `TuningRoundTests` tries every move in every state three strings can reach, and `TuningRoundRecordingTests` plays recorded notes through the real tuner into it.
  `-plState tuner=demo-wait`, `demo-hold`, `demo-finish`, `demo-call`, `demo-call-auto`, `demo-all` and `demo-listen` show one still page each; `demo-run`, `demo-one`, `demo-last` and `demo-slip` play strings through the same round and views.
- **The sound of a finished string (`FinishChime.swift`, `chime` in `ios/Packages/.architecture.json`):** the round's `finished` calls `Tuner.playFinish(ofString:isLast:)`, which makes a bell on the string's own note at the tuner's A4 (`FinishChime`; the last string's bell runs through every string's note) and plays it on an engine beside the microphone's.
  The page adds the tap: a success haptic, and a heavy one after it for the last string.
  The microphone stays open, and `ChimePhase` has the tuner drop what it hears while the bell sounds and until the room has stopped ringing (`ChimePhase.echo`, counted from the last window heard plus the most a phone hands over late, `ChimePhase.burst`); then the note follower starts again, since a tuner left listening took the bell for another string.
  In a tuning whose next string lies at 1.5 times the finished one, a next string plucked while the tuner drops what it hears may have to be plucked again.
  A bell sounds only while the tuner listens: whatever closes the microphone (the page left, the app behind another one, a call, Hear the note) stops it, which rule R12's spec states as `ChimeFits`.
  The speaker button beside Auto is `Tuner.setSound(on:)`, kept under `tunerSoundOn` (`TunerSound`), on when unset.
  `FinishChimeRecordingTests` mixes the bell into recorded notes at three loudnesses and plays them through the tuner and the round.
  Unproven until heard on a phone beside a guitar: how loud the bell is, the tap, and headphones (`docs/RELEASE.md`, the owner's check).
- **Fixtures:** `TunerFixtureTests` plays 27 recorded acoustic guitar notes (NSynth, CC BY 4.0, `PraiseLineupTests/Fixtures/Tuner`) through the tap's window code at the recorded level, -30 dBFS and -42 dBFS with room noise at -66 dBFS.
  Done when no wrong string shows, blank time is under 5% of the ringing time, and an A 36 cents flat reads Tighten.
  One guitar of the recordings glides 20 to 40 cents sharp for about two seconds after a firm pluck, so "the first number is within 6 cents of the pitch a second later" is asserted only for the guitars that hold their pitch; the rest is piece 2's: the needle moves at once, and the fixed number shows only measured, settled readings and then changes at most 6 times a second.
- **Hear the note (`ReferenceTone`):** the string's pitch with three overtones and a decay, 2.5 s, made on the device and played on an `AVAudioEngine` (`AudioOutput.engine()`, so a silent launch plays into memory).
  `Tuner.playNote(ofString:)` closes the microphone and the listening session while the note plays and opens them again after, and `ingest` ignores windows while `playingString` is set, so the tuner never reads its own tone.
  Leaving the page, the app going behind another one, another string, another tuning or A4 stops it.
  The tuner holds the audio session for the note (`PlaybackSession.claim`), so a call or Siri during it reaches `Tuner.systemEvent`: the note ends, the tuner keeps its claim through the call (so its handler stays), and it waits for iOS to give the audio back like any other listen; the claim ends when it listens again or the page is left, and never with another note played meanwhile.
- **Strum check (`StrumCheck.swift`, `strum check` in `ios/Packages/.architecture.json`):** `StrumState` is `off`, `waiting` or `result`, moved only by `StrumState.after`.
  While it is open the tap's `WindowListener` also feeds a `StrumCapture`, which notices a strum (the newest samples 2.5 times louder than the window before; a capture's first window only seeds that loudness), waits 0.12 s, takes the next 32,768 samples and hands them to `StrumAnalyzer` (a read with fewer than two strings heard is a loud room or a voice and is dropped, leaving the prompt or the last result): a Hann-windowed FFT of 65,536 points, and per string the strongest peak within 100 cents of its pitch (refined between bins, 12 dB over the spectrum around it, not on the search's edge), else the same for its second partial, else Not heard (the second partial is not tried when it sits within the reach of another string's pitch, as in Drop D, where it would be the D string's).
  A string that is not played can still read when another string's partial sits on its pitch (a low E's third partial is the B), so it is a check by eye, which is why it sits beside the string-by-string tuning.
  Tested on strums mixed from the recorded notes; unproven on a phone's microphone in a room.
- **Fixtures for other tunings:** `TunerInstrumentTests` reads every string of every catalog tuning in Auto from `Fixtures/Tuner/Tunings` and `Fixtures/Tuner` (NSynth, CC BY 4.0): acoustic guitar samples for the guitar's pitches and, as no public ukulele recording of single open strings was found, for the ukulele's too; electric bass samples for the bass.
  The bass samples are sample-library notes, not a bass guitar in a room.
- Asks for microphone permission only when the tuner first opens.

**Key detection**

- Analyzes a song's recording or microphone input against the chord chart in all 12 keys to find the most likely key (`KeyFinder`).
  The user taps "Find it from a recording" in the song editor, which listens through the microphone or reads an audio file from the Files app.
- FFT analysis with a 2,048-sample hop (Decibel scale, overlapped windows) computes energy in each semitone band for the chart's chords across a 5-second window.
  Matches the chart transposed to each of the 12 keys against the recording's energy profile.
  Returns the three best-scoring keys with their confidence scores.
- Shows a sheet (`KeyDetectionSheet`) with the three results; the user taps one to confirm or dismisses the sheet to keep the original key.
  Nothing is saved until confirmed.
- Audio files are picked from the Files app (MP3, M4A, WAV, AIFF) and read where they are, never copied or uploaded.
  Microphone input works at 44.1 or 48 kHz.
- Asks for microphone permission only when the user taps Listen (the first time key detection is used).
  A cancelled or denied permission shows a file picker fallback.
- Tests render chord progressions as stacked harmonics, so the suite can check detection accuracy without shipping audio files (`KeyFinderTests`).

**Recordings**

- The Play along tool (an own-audio player in Tools) was removed in PLS-890.
  At launch `PlayAlongLeftovers` deletes its Audio folder and `playerFile` setting once; the key finder still reads a picked audio file (MP3, M4A, WAV, AIFF; `KeyDetection.allowedTypes`).
- Apple Music and Spotify tracks cannot be used (DRM; no audio access, sources 8 and 9).
- Song parts (PLS-786 piece 2; on for everyone since 0.6.0): while an Apple Music recording plays for the song (its own version, not the sing-along one), the Listen strip shows a "Jump to" row with one button per part the recording sings, in the order it sings them, and a tap on the name of a section the recording sings moves the recording the same way (while the click's light is on, that tap still catches the light up; a section it does not sing keeps its note tap).
  A Spotify recording gets no row and no LRCLIB request (PLS-1065: Spotify's Developer Policy III.5 bars lyrics with its recordings, and its Developer Terms IV.2.5 keep its track data from other services); the move goes through `ListenStrip`'s `seek` and `AppleMusicPlayback.seek`.
  `SongParts.parts` reads the recording's timed lyrics (`SongPartsSource`, LRCLIB, queried with the title and artist the player reports) against the chart's words with `ChordTiming.trustedSeconds`, the three-words-in-a-row matching of chord timing: a section is a part at the first second of its words that match, when its opening is matched, and `laterPasses` adds each later time the recording sings a section again.
  A recording with no timed lyrics, or lyrics that match no section, shows no row, only the position bar.
  Nothing here lights the chart with the recording: no part is marked while the recording plays (Spotify's Developer Policy III.6, Apple's DPLA 3.3.6(D)).
  Tests: `SongPartsTests`; `ListenStripUITests` runs the buttons and the section tap on Apple Music (`-plState appleMusic=demo,parts=demo`) and shows a Spotify recording gets none (`spotify=demo,parts=demo`).
- Listen (Spotify): the song page's Listen sheet opens the song in the Spotify app.
  A Spotify account the person connects in Settings (PKCE, no client secret; tokens in the Keychain marked this device only; nothing reaches the server) plays a recording the person picked from a title search (up to 10 results, remembered per song on the device) through the Spotify iOS SDK's App Remote, with a strip above the dock and a play control in stage mode.
  The strip is the same for Spotify and Apple Music (PLS-787): cover art with 4-point corners (Spotify's through the App Remote image API, Apple's read from MusicKit's artwork address), play or pause, Stop, a position bar, Change recording and Open in the app that plays it; Spotify's own icon (`SpotifyMark` in the asset catalog, from Spotify's developer design page) leads Open in Spotify.
  Stage mode shows the same while a Spotify recording plays (PLS-1065, Spotify's design guidelines): under the top bar, the cover (left out at accessibility text sizes), track, artist and Open in Spotify led by the icon (`StageNowPlaying`); an Apple Music recording shows none.
  Listen's Spotify results and saved pick each have the icon as an Open in Spotify link to the track (`SpotifyTrackLink`).
  Settings' Spotify group and Connect Spotify in Listen link the app's terms of use at `https://praiselineup.com/terms` (`PLContact.termsOfUse`); the app stays on Spotify's Personal tier.
  At accessibility text sizes the cover steps aside and the lost-link note takes the artist line on one line (VoiceOver reads it whole), so that bar is no taller than the playing bar.
  The controls under the chart (the strip, the dock and what goes with them) take at most two thirds of the page between the top bar and the tab bar (`SongControlsLayer.controlsShare`); past that they scroll in their own area, starting at the strip's top, so the chart keeps a third of the page, and a row the area's edge cuts through fades into the page colour where more lies past that edge; a drummer's full tempo panel opens over the chart outside that scrolling area, and where it is taller than the page it scrolls in its own area too, opening at its first row.
  On a small iPhone or an iPhone turned sideways at accessibility text sizes the strip and the dock otherwise filled the page and no chart line could be scrolled above the strip (PLS-827).
  `RecordingSession` keeps the second a lost recording reached (`keptSecond`, set by `.linkLost(_, at:)`, moved by `.keptSecond`, used up by `.resumeDone`): when the link to the Spotify app drops (about 30 s after a pause) the bar stays at that second, dragging it moves the second, and Play (`.resume`, then `SpotifyPlayback.resumeAfterLinkLost`) starts the same track again with the bar still up and moves it to the second once the track sounds; Spotify may open for a moment.
  The stage control's Play again still starts at 0. Premium is read from the Spotify app, not the Web API: after the App Remote connects, `SPTAppRemoteUserAPI.fetchCapabilities` (`SpotifyRemote.canPlayOnDemand`) says whether the account can choose a track, and a false answer ends the start with the Premium message.
  Connect Spotify also sits in Listen's view for people who have not connected (the same sign-in, `SpotifyAccount.connect(using:)`).
  At the pick's end (the track changes within 15 seconds of its length, as Spotify's Crossfade, up to 12 seconds, starts the next song early) `SpotifyPlayback` pauses Spotify before its autoplayed next song shows under the chart: the bar keeps the pick at its start and Play plays it again (`endedPick`, the lost-link move with kept second 0).
  A track change earlier in the song is the person's: `RecordingSession.movedOn` (events `.movedOn`, `.movedOnSettled`) shows the other track on the bar with Use for this song (saves it as the pick) and Back to the pick (starts the pick again); `spotify=moved` shows it.
  Listen's Apple Music view has Open in Apple Music beside Change recording (`AppleMusicTrack.openURL`, the catalog address, which opens the Music app; unverified on a device).
  The design is the cards `listen-strip.card.html` and `spotify-attribution.card.html` in `design-system/delivered/components/music/`.
  The client id is `SPOTIFY_CLIENT_ID` in Infisical (dev), written to the git-ignored `ios/Config/Spotify.local.xcconfig` by `ios/Tools/write_spotify_config.sh`; a build without it offers Open in Spotify only.
  Spotify's development mode allows five accounts and Premium; `-plState spotify=demo` shows the strip without Spotify, and `spotify=lost` shows it after the link dropped.
- Listen (Apple Music): anyone who has not connected Spotify gets Apple Music behind the same Listen sheet, strip and stage control, through MusicKit (`AppleMusicPlayback`, `Listen/AppleMusicPlayback.swift`).
  Apple's permission sheet asks only when the person taps Allow Apple Music, makes a setlist's playlist or opens New releases (`NSAppleMusicUsageDescription`); without a subscription Apple's own offer shows and Open in Spotify stays on the Listen sheet; the strip's link opens the song in the Music app at the address MusicKit gives the song (`Song.url`; unverified on a device).
  When MusicKit cannot read the subscription (no connection, or Apple Music's terms not yet accepted in the Music app), `AppleMusicAccess.unreadable` shows no offer but Try again on the Listen sheet, the playlist sheet and Settings' Apple Music row; a failed read never takes away a recording that already plays, and a cancelled read leaves the state as it was.
  Search is `MusicCatalogSearchRequest` (10 results), the pick is remembered per song on the device, one per service, and the player is `ApplicationMusicPlayer`.
  No key or secret of ours is involved: the MusicKit service must be ticked on the app's App ID in Apple's developer portal.
  MusicKit does not play in the simulator; `-plState appleMusic=demo` shows the strip without it.
- Sing-along versions (PLS-490; `Listen/SingAlong.swift`): a song has a second pick per service, `spotifySingAlong.<id>` and `appleMusicSingAlong.<id>` in `RememberedRecordings` (UserDefaults, device only, never synced), and `listenMode.<id>` remembers which version the person chose last (`RecordingMode`: recording or singAlong).
  `RecordingSession.choice(for:)` (with `source(for:)` as its service) says which version plays, falling back to the recording when the sing-along pick is gone, and every start carries that version into `RecordingSession` (`version(for:)`), which the strip and the stage button read instead of the saved choice; a recording belongs to the song on screen: the song page and stage mode send `.shown(songID:)`, which stops a start still in flight for another song and pauses one that plays (`recording_leave: pause`), and the stage button's action and words come from `RecordingSession.control(for:choice:paused:)`; `RecordingSession.pick(for:mode:)` asks for exactly one version, for the strip's switch.
  The Listen sheet's Recording / Sing-along choice runs `SingAlong.queries` (the title with "instrumental", "backing track" and "karaoke") through the service's own search, three at once, and `SingAlong.merge` drops duplicates and titles that do not hold the song's title (letters and digits, folded for case and accents), reads a key from each title (`SingAlongKey`: "Key of G", "High Key - Bb", "Key: Eb", "Key of C-D"), sorts the chart's key first, then a singer's key, then titles that say instrumental, backing, karaoke or playback, keeps 10, and one failed search is left out; when the rest find nothing, the sheet says some searches could not finish rather than that none was found.
  The sheet's search, results, keep and forget for both services run through one machine, `RecordingPicker.handle` (`Listen/RecordingPicker.swift`, run by `RecordingPickerModel`; listed in `ios/PraiseLineup/.architecture.json`), and a Spotify sign-out during a search says the sign-in ended.
  The strip's switch plays the other pick from the beginning, or opens Listen on its choice when there is none.
  No Plus check and no server call; Spotify's search needs the connected account, so a sing-along list there is only as good as Spotify's own search (not measured).
  `-plState appleMusic=demo` gives three sing-along versions per title.
  Listen's device keys (`spotifyLink.`, `spotifyTrack.`, `appleMusicTrack.`, `spotifySingAlong.`, `appleMusicSingAlong.` and `listenMode.<song id>`, and `appleMusicPlaylist.<date id>`) follow an id when it is renamed (a first save): `DeviceKeys` in `Listen/SpotifyListen.swift` is the one list of them, `Store` calls it from `applySaved`, `renameSong` and `renameService`, and copies rather than moves the keys of a bundled starter a group adopts, since Just me and other groups still show it under its bundled id; a recording playing under the old song id follows the new one (`RecordingSession` event `songRenamed`).
  Erasing the device (Start over, or erase on sign-out or delete; `Store.wipe`) forgets every one of them, and the recording tempos and recordings ReccoBeats answered (`recordingTempo.v1`, `recordingFinder.v1`), with `DeviceKeys.forgetAll`: a starter song keeps its id on every start, so a pick kept under it would come back after Start over.
  A group or a person leaving forgets those of the songs and dates that left, and every tempo and recording (`DeviceKeys.forget`, section 7).
  A launch with a new data root (`-plDataRoot`, the UI tests) starts empty, so a test starts with no pasted link, pick, playlist or kept tempo an earlier run on the same simulator left.
  A key added per song or date goes in `DeviceKeys`.
  The Spotify start's 20-second limit counts only while the app is in front, and on return a recording whose link dropped connects again (`SpotifyPlayback.appActive`) without playing the track again or waking Spotify.
  A second tap on Connect Spotify while a sign-in runs opens no second one.
- Setlist to an Apple Music playlist (PLS-333; `Listen/SetlistPlaylist.swift`, `Listen/SetlistPlaylistSheet.swift`): Make Apple Music playlist under a date's setlist, on This Sunday and on the date page, opens a sheet that makes the playlist at once.
  `SetlistPlaylistMaker` takes each song in `Lineup.ordered(bySets:)` order from the first Apple Music song link among its reference links (one `MusicCatalogResourceRequest` for all of them; a song page or an album page's `?i=` track), else the person's Listen pick for Apple Music, else the best `MusicCatalogSearchRequest` result for its title (the first whose title, without a bracketed part or what follows " - ", is the song's, else Apple's first).
  It saves with `MusicLibrary.createPlaylist` and keeps the playlist's id per date on the device (`RememberedPlaylists`), so a second tap replaces that playlist's songs with `MusicLibrary.edit` instead of making another; a playlist the person deleted is made again.
  When no song is found no playlist is made.
  The library side is the `AppleMusicLibrary` protocol, with a stand-in in tests and under `-plState appleMusic=demo`; `appleLink=well` gives that This Sunday song a leader's Apple Music link.
  Saving needs the subscription and Sync Library on; the usage string says the app saves a setlist as a playlist when asked.
- New releases from the group's artists (`Listen/ArtistReleases.swift`, `Listen/NewReleasesSheet.swift`; what the person sees is in PRD 6.3): `ArtistReleases.artists(in:)` reads the artists from the non-starter songs' artist lines, split on commas, ";" and "feat." so a band's "&" stays.
  `NewReleasesLoader` asks the `AppleMusicReleases` protocol about each artist by its whole name, then, when that finds nothing, by each piece of a joint credit of two or more words.
  The MusicKit side is a `MusicCatalogSearchRequest` for artists (5 results), keeps only the one whose name is the same, and reads its `latestRelease`, `fullAlbums` and `singles`, paging up to three batches while they still reach into the last 90 days; `ArtistReleases.recent` keeps those days, newest first, and drops a single that shares an album's title.
  Only artist names are sent and no subscription is needed.
  `-plState appleMusic=demo` gives a stand-in catalog, and `artistSong=1` adds a song with two named writers.

**Pad (stage mode)**

- Stage mode's top bar has a Pad button.
  It is off until the person taps it, then plays a soft pad in the key the stage shows for each song: the person's own key for the song, else the song's.
  A second tap, or leaving stage mode, fades it out over 3 seconds.
- The pad and a streamed recording never sound together (PLS-1065; the pad lets other apps' audio mix in, and Spotify's developer policy III.7 bars mixing its recordings): whichever starts second wins.
  Turning the pad on pauses a recording that sounds, or stops one still starting (`RecordingSession` event `padStarted`, moved as the click's `clickSounds` is), and Play on the recording fades the pad out (`StageView`).
  `StageModeUITests` runs both orders with `-plState spotify=demo`.
- Made on the device (`PadSound`), so nothing is recorded, licensed or downloaded: sine partials of the key's root, its fifth and its octaves, with no third, so one pad sits under a song in the major key and one in the minor key.
  The root lies from G2 to F♯3.
  Each voice is tuned a fraction of a hertz apart in the left and right channels and swells slowly; every partial and swell turns a whole number of times in the 12-second loop, so the loop plays on without a click.
- Each key loops on an AVAudioPlayerNode of its own, three at most.
  A song in another key fades across over 4 seconds on an equal-power curve (`PadMix`), so the two keys overlap with no gap; a song in the same key plays on.
  A key's first loop is made off the main thread while the key sounding now holds; the last three keys' loops are kept.
- The click and the pad share the audio session (`PlaybackSession`, state `inactive`, `playing`, `listening` or `interrupted`): each claims it while it sounds, and it is let go only when the last is done, because letting it go stops every running engine.
  Other apps' audio mixes in only while every holder allows it (the click and the pad do, the tuner's reference tone does not).
  The tuner and the key finder hold it while they listen: the key finder in the recording category, and the tuner, which also plays the sound of a finished string, in play and record, to the speaker or Bluetooth headphones, in measurement mode, which sounds in Silent Mode; it also asks iOS to let the phone tap while it records (`setAllowHapticsAndSystemSoundsDuringRecording`), which iOS otherwise blocks.
  Because that session plays, headphones that come or go stop the tuner's engine, and the tuner opens the microphone again on the engine's configuration-change notification.
  A listen that ends under a holder still playing gives the playback category back instead of letting the session go.
  The session observes iOS's interruption notification once and tells each holder and listener (`AudioRunEvent.systemStopped`, then `systemResumed(shouldResume:)`).
  Each sound holds one `AudioRun` value (`stopped`, `starting`, `running`, `suspended`, `failed`; `AudioRun.after` is the one function): a call leaves the click `suspended`, shown as stopped, and they carry on by themselves only when iOS offers to resume (`resume: carry-on`), with the song and tempo the screen shows then: a song or tempo change on the Tools, Song or stage screen during the call retunes the suspended click (`MetronomeEngine.retuneSuspended`, or its `bpm`), and stage mode stops another screen's suspended click as it stops a running one; the pad stays on and `suspended`, carries on on iOS's offer, and otherwise comes back at the next song; the tuner's microphone is one `ListenPhase` that closes for a call and opens again when iOS gives the audio back, offer or not, since the Tuner page has no Listen button, and Tools wants it only while its Tuner page shows (the app going to the background does not close it, so stage mode over Tools is never interrupted; a microphone left open when the app goes to the background is not closed by this change).
  The key finder ends its listen at a call.
  A route change still restarts the click and the pad through the engine's configuration-change notification.
  Not yet run on a phone call (unverified on a device).
  A tuner behind the call screen when the call ends does not open the microphone there; it listens again when the app is back in front.

**Backing band (PLS-489, built; piece 1 of the plan)**

- Drums, a plucked bass and a chord pad, all made in code (no recording ships, nothing is licensed), play with the song page's click from the chart's chords in time.
  Apple's sequencer and a sampler are not used: the band rides the click's own sample clock, the one that lights the chords, so there is no second timing source to line up.
  Stage mode keeps its own Pad and has no band; Tools has no chart, so no band either.
- **Chords** (`ChordTimeline`): each `Entry` keeps its chord as written; an entry that repeats a section records where the stretch it replays starts and its length, and `played` writes the repeats out in order, marking where each section opens.
  The chart's lights are unchanged (a repeat lights nothing).
- **Arranger** (`BandArranger`, `BandStyle`, pure): the person's key (`ChordDisplay(writtenKey:key:)` at capo 0, so a capo never moves the band), the click's tempo, time signature and count-in.
  Per click step (an eighth note, or in compound time a third of the big beat) it returns drum hits, one bass note and one pad chord.
  The bass plays the chord's root, or its slash note, between E1 and D♯2 on the chord's first step, then the style's steps, the last step leading into the next chord by a semitone; a bass-only mark such as /C♯ moves the bass under the held pad chord; an optional chord in brackets plays; N.C. or text that is no chord rests bass and pad.
  The pad voices root, third, fifth and seventh between E3 and G4, nearest the last chord.
  Styles are tables, as `MetronomePattern` is: Straight 8ths and Ballad (4/4 and every other meter that is not in threes over quarter notes, 2/2, 2/4 and 3/2 included), Waltz (3/4, 6/4 and 9/4) and 6/8 (9/8 and 12/8 by the big beat), which give every time signature in the starter library a style.
  A 3/2 hymn therefore plays a duple style, since no Waltz is offered for a half-note denominator.
  The default is the first style that fits (Ballad under 80 bpm in the meters with Straight 8ths and Ballad).
  A fill closes every fourth bar and the bar before a new section.
- **Sounds** (`BandSound`): bass is a Karplus-Strong string tuned with a first-order all-pass in its loop, a sine under it and a soft saturation; the pad is a few sine partials a note, split a hair in pitch between left and right, slow attack, release crossing into the next chord (vDSP).
  Drums are `DrumKit` as it is.
- **Engine** (`BandLanes`, in `ClickPlayer`): a bass lane of two player nodes and a stereo pad lane of four, used in turn so a release rings under the next notes (the pad's 0.35 s release outlasts two one-beat chords at 250 bpm), started at the click's host time and given buffers at explicit sample times.
  Each note is rendered once for its pitch and length (25 ms and 50 ms steps) and kept; the first two bars are rendered before the click starts and the following bars on a queue of their own, a note reached first being rendered where it stands.
  A tempo change moves the band with the click (it is indexed by the click's step).
  With a band the click runs in eighths with the drum beat's sticks as the count-in, and the band's drums replace the pattern's after it; bass and pad start on song step 0. When the click resumes part way into a chord (a Band change, a route change), the band strikes the chord and bass note held there for the steps they have left; a change of key, of the chart's chords or of the style the tempo picks while the band plays rebuilds it from the top of the next bar.
  `BandSound.headroom` (0.55) keeps the loudest sum under full scale at 250 bpm (tested in every style).
  The band plays the song once, rings the last chord out and stops the click (`MetronomeEngine.followPlayer`).
  It holds the click's audio session claim, which lets other apps play along.
- **Choice**: the song page's Sound sheet, opened from the tempo bar's Sound pill or, for a drummer, from the Sound button on the drum panel, has a Band section when the song has chords: a switch, the style where more than one fits, and a switch each for drums, bass and pad.
  It is kept with the person's song preferences (`SongPrefs.band`), never the team's song; a drummer's band starts without drums.
  Changing it while the click plays carries on from the top of the next bar, as a change of sound does; a band switched on once the click has passed the song's end plays the song from its top, without a count-in.
  A song with no chord says what it needs.

---

## 9. Chord engine (new)

1. Write the test cases first, from music theory and real charts:
   - all 12 keys, with sharps or flats chosen by the key;
   - slash chords, F sharp and G flat, D flat;
   - capo shapes and Nashville numbers;
   - section and repeat expansion.
   - The old web app's test list may be read as a checklist of cases.
     No code is copied.
2. Write `ChordKit` until every case passes.
3. View settings come from the member's own preferences: a personal key on library songs, a personal key override on lineup songs (shown with a "Not the team key" badge), capo, lyrics only and text size.
   They are stored on the server so they follow the member to the iPad, and never change the shared song or lineup.
   - A chart keeps its song's mode in every key, so a saved key is read in that mode (`KeyNames.inMode`): the person's own key through `Song.chartKey`, which the Key button, stage mode and the drawings use, and a date's setlist key in `Song.played(in:)`, which `Store.lineupSong` uses.
     Before the Key sheet offered minor keys, a key chosen for a minor song was saved as a major name ("G" for a song in Em, which the chart plays as Gm); such keys still arrive from older versions, other devices and the server, so they are read as minor rather than rewritten.
     A new choice is saved in the song's mode (`SongPrefs.choose`).
     A song moved to a date's key keeps each chord's letter there, double accidentals included (`Transposition(playing:in:)`), so a chord read in another key has the name it has straight from the song's own.
     The recording's key (`Song.originalKey`) is read in the song's mode too: before the song editor offered minor keys it saved a minor song's recording key as a major name ("F#" for a song in Em).
   - Keys are named as players write them (`KeyNames`): C D♭ D E♭ E F F♯ G A♭ A B♭ B, and Cm C♯m Dm E♭m Em Fm F♯m Gm G♯m Am B♭m Bm for the minor keys, so a chart moved to C♯ or G♯ minor spells its chords from C♯ or G♯, never from D♭ or A♭ (issue #1001).
     Any other spelling a chart, an import, the server or an older version holds, such as "Dbm" or the "D♭m" and "A♭m" earlier versions saved, reads in these names (`KeyNames.normalized`, which every `Song` passes its key through, and `KeyNames.inMode` for a saved key); nothing saved is rewritten.
     The server stores a song's, a person's and a setlist's key as the app sends it, so an older version keeps showing its own spelling of the same key.
     Chart lines take ChordPro's ASCII spelling (`KeyNames.chordPro`: "Eb", "C#m"), and an imported or typed minor key stays minor (`SongImport.libraryKey`).
   - A chord picked in Edit chart while reading in another key is written as the song's own key names it (`Transposition.inverse`): D/F♯ in a song in G, also when the reader's chart showed it as C♯/F.
     A note of the song's scale takes the scale's name, and one outside it keeps the letter it was shown with.
     Where that letter is no guide, because the reader's chart shows a plain note for a black one, a bass counts from its chord's root (E/G♯), a diminished root is written sharp (G♯dim) and any other root takes its Nashville degree's name (E♭ in G).
     Read in the song's own key, a typed name is saved as typed.
4. Each chord is a tappable element that knows its spelled name and, with a capo, its shape name, so the diagram sheet looks up the right fingering.
5. Credits directives: `{title}`, `{artist}`, `{composer}`, `{lyricist}`, `{copyright}`, `{ccli}`.
   `{meta: artist Jane Writer}` reads as `{artist: Jane Writer}`, and writer or copyright lines a chart repeats add up; of two `{ccli}` lines the last counts.
   A song's chart names every credit printed under it but the church's own licence line: `SongCredits` (`Domain/SongCredits.swift`) makes the two agree whenever a song is made or its chart is set, except a licensed catalog song's.
   The server keeps the chart and one field each for the writers, the copyright line and the number, so which of two writers wrote the words, and where one copyright line ends, reach the group's other phones only in the chart (rule R31, `docs/ARCHITECTURE.md`, "Rules to prove").
   The server refuses an empty copyright line, so a song with none is sent "Copyright not stated", which is not printed when it comes back.
   Import maps them to song fields instead of dropping them; the SongSelect PDF reader writes them from the sheet's header and footer (section 15).
   `{tag: ...}` lines are the song's tags, once each and in order (PRD "Song tags", `ChordKit/SongTags.swift`).
   - Key directives beside them: `{key}` is the chart's written key, `{original_key}` the recording's, and one `{x_singer_key: Anna Visser: G}` line per singer holds the key that person leads the song in (PLS-328, `SingerKey` in `ChordKit/ChordPro.swift`).
     ChordPro leaves `x_` directives to the app that wrote them, so other apps skip them; in the chart they reach every device of the group with the song, and the server stores them unchanged.
     The song editor shows them as fields and writes them back above the chart.
     Its Key menu offers all 24 keys, the song's own mode first, since it sets the mode as well as the tonic; its Original key menu and the singers' keys offer the 12 in the song's mode, and a song moved to the other mode takes them along (`SongEditorDraft`).
     Every key is written in ChordPro's ASCII spelling with a minor key's "m" kept (`KeyNames.chordPro`: `{key: F#m}`, `{original_key: Ebm}`).
     The editor's chart is a text view in a box of 300 points, taller with the text size up to 420, that scrolls inside itself (`SongEditorChartTextView`, PLS-1183), so a key lays out only the lines near what shows.
     Each key is one state write, and the Back that asks before leaving stands in from the moment a field takes the keyboard.
6. **Fit to one screen** (PRD 6.1 C): the song is laid out as whole sections.
   FitLayout measures each section at a candidate text size, lays out Auto as two columns on every display (PLS-585) and up to three on a display 900 pt wide or more (using the third only where every chord line fits one row), except where a word would break at the smallest size or a column would be under seven text sizes (`ChartFitter.minColumnSizes`), one column needs fewer pages, or the second column would stay empty; a song set to 1 or 2 keeps it, stage mode follows it, and with Fit off Auto is one scrolling column.
   It searches the largest size at which every section fits in the visible area, never below the person's smallest size.
   The search starts at 30 pt, or on an iPhone at 18 pt (`ChartFitter.iphoneFitLimit`, passed as `largest` by the song page; stage mode and iPad keep 30), clamped up to the smallest size.
   Sections stay whole unless one is taller than a column, or moving one whole would leave the column before it under a third full (`ChartFitter.mostlyEmpty`) while the next column is on the same page; a section that fits a column never splits across a page turn.
   Repeats render once, then as a one-line reference.
   Lyrics only, hidden notes, rotation and a size change rerun the fit.
   If nothing fits at the smallest size, the layout falls back to pages.
   The credits and the Mark ready row stand under the last column of the last page, planned as rows: the fit breaks each credit into rows as Core Text breaks it and the chart places each row at the pitch `plText` sets between a wrapped credit's rows, so SwiftUI's own rounding of that spacing does not decide the height; where that page cannot hold them under the line it must start with (at the accessibility text sizes on an iPhone the credits wrap and take half a page), they take a page of their own (issue #1047).
   On the song page a page can still be too short for one line: at Accessibility XXXL on an iPhone the title and details above the pages take two lines each, and one line wrapped into three rows with its section's name is taller than the page; packed there anyway, it would run on under the page dots.
   There the chart scrolls at the smallest size instead, as with Fit off (`ChartFitter.pagesHold`, `shortPagesScroll`); stage mode keeps its pages.
    The fit outputs a chart plan (`ChartPlan`, with `ChartLayout.plan`): for each line the frame of every piece of text, on one row as whole segments or word by word on the rows `ChartLineWrap` gives, the room of each hyphen and each note, and the line's height; for each section its heading blocks; and the credits' rows and height.
    The chart (`PLChordChart`) draws exactly that: each text is placed at its planned spot at its own size (`PLPlacedLayout`), and each line, heading and the credits take their planned height, so the fit and the drawing cannot disagree on a row count and a measuring error is at most a pixel of overlap.
    A chart without a plan (a card in a list, Edit chart) draws each line word by word at the room it is given.
    The fit measures each text as SwiftUI lays it out on the screen's scale (`ChartFitter.displayScale`, 3x where none is given): the face at the whole point size SwiftUI draws a Dynamic Type face at, and each text's width and height on the screen's whole pixels.
    The scale stays out of the traits the fit's fonts are scaled from, since UIFontMetrics given a scale rounds a size to that screen's pixels.
    The song page measures what stands under the last column (the progress row and Mark ready) from a hidden copy of it, as it measures the header, and where its page dots start from the page control itself (`PageDotsProbe`); the fit keeps those rooms free.
    `ChartPlanPageHeightTests` draws every page the fit plans, on 2x and 3x screens at all 12 text sizes, and finds it as tall as the plan says; a Debug build logs a column drawn at another height (category `chart-plan`).
7. **Text size:** A− and A+ step the size and turn Fit off for that song; both are stored in the member's song preferences.
8. **Appearance:** Automatic, Light or Dark through `preferredColorScheme`, stored on the device, with a separate choice for stage mode (`PLStageAppearance`: Same as app, the default, Dark or Light; key `stageLook`, so an earlier saved Dark or Light is not carried over).
   Welcome is dark whatever the choice, so a message that comes over it is drawn dark: the app's root turns the window dark first and holds the message until then (`MessageLook`), since iOS gives a message the window's look as it opens.
   Same as app on Automatic sets no scheme of its own, so stage mode follows iOS live; it uses the chosen light theme.
   Light mode also takes one of the light themes (`DesignTokens.lightThemes`, picked in Settings; `design-system/README.md` "Light themes").
   The theme also sets the app icon (`--theme-icon` in `themes.css`, `PLLightThemeToken.appIcon`): `AppIcon` is the main icon, the others are alternate icons set through `setAlternateIconName` when a theme is picked.
   Chords, lyrics and notes use colours checked for contrast in both.
9. **Song notes:** stored apart from the ChordPro text, anchored by section index and line index, so editing the chart never edits a note.
   If a chart edit removes the line, the note moves to the start of its section.
   Private notes sync only to their author's devices.
   **Typed notes (Domain/LineNotes.swift, Screens/Song/LineNoteSheet.swift):** tapping a line or a section's heading on the song page opens a sheet to type one note for that place (a heading takes the tap across its column and in the gaps over and under it, as its words are only a text size tall; `LineNote`, section counted before repeats are folded, `line` -1 for the heading; one note per place and person, at most 300 characters; a heading that shows its own note and one moved there opens both in one field, and Save keeps one note there, shared only when all of them were (`NoteSharing.stays`), and Save there stops the sharing of the ones that were, staying off while the text is over the limit; the words under the field say who reads the note, `LineNotes.readers`: the team when it stays shared, also where the sheet has no switch, as on a song opened from Library).
   The notes are laid onto the chart as note chips after the repeats are folded (`Store.withLineNotes`), after a `{comment}` already on that line, so the fit counts them as it counts a comment; the Show notes switch hides them with the comments and stops the tap.
   A note on a group's song goes up as a song note (`OutboxOp.lineNote`, `SyncEngine.sendLineNotes`, through the same `sendNoteCopies`): body is the text, with `sectionIndex` and `lineIndex` (the server cannot change either afterwards, nor the lineup song it names); a note whose body is not a drawing is a typed note.
   A leader who opened the song from a date can switch on **Share with the team** in the sheet, which patches `shared` or, if the note names no lineup song yet, makes the note again naming it; as with drawings only a changed note is sent (`LineNote.unsent`) and a pull leaves only that one alone; teammates keep a shared note under `sharedLineNotes` with the author's first name, and a tombstone takes it away.
   Stage mode shows the notes too.
   Notes on a song the server does not have stay on the device.
10. Fixtures live in `Packages/ChordKit/Tests/Fixtures/` as ChordPro input and expected output.
11. **Drawn notes (ink, PRD "Drawn notes"):** a PencilKit canvas over the chart (`Screens/Song/InkCanvas.swift`), with Apple's tool picker while Draw is on.
    On a paged chart the song's header sits above the canvas; on a scrolling chart the canvas covers the header too, so ink drawn there still shows, and while Draw is on a finger touch that starts on the header goes to it (its badges: back to the team key, back to the key a drawing was made in) instead of drawing, while Apple Pencil still draws there (`inkLayer` `fingerPassesAbove`).
    The picker floats where a person can move it (an iPad's palette; on an iPhone a pen button that opens it), at the bottom of the window over the dock by default, and `frameObscured(in:)` answers no frame for a movable picker when it first shows, so the app cannot read where it is from that; shown again for another canvas (a paged chart makes its pages again when the device turns) it names the frame of the pen button or palette itself, which counts as floating too, since only a docked picker's frame reaches across the window or down it.
    The canvas (a `PKToolPickerObserver`) tells the song page whether the picker floats when it shows and that answer changes, and while Draw is on and it floats the page's controls (the Listen strip, the dock or a drummer's tempo panel, and the click's bar) sit under the top bar instead of under the chart (`SongPageModel.controlsOnTop`).
    A picker docked along an edge names the frame it covers, and the controls stay.
    On an iPhone the pen button floats over the tab bar's leading end and would hide Home, so while the controls sit on top the page narrows the tab bar's frame to start beside the button, or end beside it in the bottom right corner where a person can drag it, keeping the bar's own margin as the gap, and gives the bar back its frame on Done or when the page goes (`Screens/Song/PenButtonRoom.swift`, `tabBarBesidePenButton`).
    The page finds the button by Apple's accessibility identifier for it, `Drawing-Palette`, in its own window, each time the canvas posts that the picker has shown or changed what it covers (`PenButtonRoomView.toolsShown`, a notification, so the song page's state does not change for it), and watches its layer for a drag, since PencilKit tells nothing when it moves; it steps around the button only once the button rests at an end of the bar, so the tools opened out to a strip across the bottom leave the bar as it was.
    No tab bar holds the page in an iPad's split view, and on its side the bar's tabs sit clear of the button, so nothing moves there.
    The picker keeps the tool last picked in the app's settings; a launch with a new data root (`-plDataRoot`, the UI tests) starts it on the pen.
    The chart is not a fixed page, so a stroke is kept at the word nearest its middle: its chord-and-syllable piece (`Domain/Ink.swift`: section after repeats are folded, line in the song's section, segment of the line) and which word of that piece it is, or which bar of a row of bars (`InkWord`), with its path in text sizes from the piece's top left corner; `PLChordChart` reports every piece's, word's and bar's frame through a preference and the canvas composes the ink at each fit, so a stroke follows its word through a new text size, columns, rotation or page, also where the word's row breaks away from its chord, and a mark on a bar stays with its bar where the row of bars wraps.
    The gap under a row belongs to the words over it, down to the capitals of the next row, so a line drawn just under a word is that word's and not the chord's below; a mark on a chord is the chord's, and a chord or a note written by hand over the words or in the margin stays in one piece, with the word its first stroke is nearest (`InkMath.places`).
    A leader can change the chart after a drawing was made, so each layer carries the chart its places are counted on, with its text (`KeyedChart.chordPro`), and every reader finds each word on the chart as it is now (`InkLayer.named(on:)`), on every phone and in whatever order it reads the song and the drawing.
    `ChartWordMap` (`Packages/ChordKit`) works that out from the two texts alone, for drawings and for a person's chord marks and added chords: lines find each other by all their words in order, then wherever they moved to by half the words of the shorter one, so a line cut in two or joined to another is followed word by word, and a line written over whole keeps its place; within a line `ChartLineModel.wordMap` names the piece and word each word's first letter is now in.
    In a row of bars each bar counts as a word, known by its chords, so a drawing on a bar follows it past bars and rows added before it; where words are written over bars, or bars over words, the drawing keeps to the line alone.
    A drawing on a chord with no word of its own, as the first of two at one place, stays on that chord (`ChartLineModel.segmentMap`), and so does a person's mark on it.
    A layer nothing changed stays stored as it was drawn, so a drawing on a line that was taken away is back when the line is.
    A drawing on a licensed catalog song carries its chart without the text, since nobody in a group may copy such a song; no leader can change its chart, and after the owner corrects its words a drawing stays at the line and place it was drawn at.
    When the person's own save moves their drawings, the layers go to the server again where they are now (`Store.sendMovedInk`), for phones whose app is from before the text was kept.
    An app from before words were kept reads the piece alone, and ink such an app drew stands by its piece until its person draws in that view again.
    A section the fit splits over two columns keeps its line numbers (`ChartSectionModel.origin`, `lineOffset`).
    A line that is gone sends its ink to the start of its section, and a section that is gone sends it nowhere (`InkAnchor.gone`).
    Ink belongs to the key, capo and view (chords or lyrics only) it was drawn in and is hidden in any other, with a badge back; a layer belongs to the chart view of its key's tonic (`InkLayer.shows`), so a drawing on a minor song kept under a key saved as a major name ("G") shows on the chart in Gm, layers kept under both names show together and are folded into one when the person next draws or shares there (the one layer stays shared only when every drawing the view showed was shared, `NoteSharing.stays`, so a private drawing never goes out with a shared one; until then the switch and the badge say shared while the team sees any of it), while sync finds a layer by its exact key (`InkLayer.matches`); stage mode shows it and lets every touch through.
    When a leader corrects only the name of the song's key, no chord moves, so the drawing stays on the chart under the new name: each layer carries the `KeyedChart` it was last named on, and every reader names it for the song as it is now (`InkLayer.named(on:)`), in whatever order a phone reads the song and the drawing.
    `KeyedChart` holds the key's name, how many chords stand on each of the 12 notes and the chart's text, and takes the move that keeps the most chords, so a drawing on another phone needs no copy of the old song.
    When the chords move with the key, the drawing keeps its name and hides like any drawing made in another key.
    A layer kept or sent by an app from before this carries no chart, or one without its text: the phone that holds it when the changed song arrives still knows the chart it was on and finds it then, also in a group that is not open (`Store.followKeyNames`), and its author's phone sends it again with the chart.
    What such an app sends after a change has every older drawing where it was first made; a phone that holds them with their chart leaves each by its word and takes only the new ones as they came (`InkLayer.placed(by:on:)`).
    Such an app still hides the drawing after the correction; when its person draws again there, the view has two notes, which show together until their next change folds them into one.
    A removed song that comes back as a new one takes the drawings and the person's own key under the name its own key has (`SavedState.takeMyPart`).
    Kept in `church.json` under `ink`, by song id.
    **Sync (PLS-110):** on a song the server has, each layer goes up as one song note (`OutboxOp.ink(songID)`, `Sync/SyncEngine.swift` `sendInk`, which shares the loop `sendNoteCopies` with typed notes, over the rows `Sync/NoteCopy.swift` describes; body `{"ink": {key, capo, lyricsOnly, groups, chart}}` with the drawings as base64, under the server's 512 KB), made once, patched on each change and deleted when erased to nothing; only a layer changed on this phone is sent (`InkLayer.unsent`), since the others may be older than what the person drew on another device; when the patched note is gone, the song's notes are read, and one the other device made in the same view is patched instead of making a second; the song's notes are read once before a note is made, so a first send the phone gave up on is taken over rather than made twice.
    A layer erased before its note id is known is kept, empty, until a send has looked for this person's note in that key, capo and view and deleted it, so a first post in flight or given up on cannot come back on the next pull (PLS-422).
    `/changes` brings this person's notes back on their other devices (a layer still to be sent wins, and only that one) and its tombstones take them away.
    A note made while the song is on this Sunday's lineup names its lineup song, and only such a note can be shared, so sharing a drawing whose note names none deletes that note and makes it again on the lineup song.
    A leader's **Share drawing with the team** switch (Display sheet, on a song opened from This Sunday, once the lineup is on the server) patches `shared`; teammates get the note in `/changes`, keep it under `sharedInk` with the author's name, and see it read-only on a second canvas under their own ink, in the key, capo and view it was drawn in, with a badge naming who drew it; stage mode shows it too, and the leader's page says "Shared with the team", or "Shared with the band" when a band holds the song, whichever group is open.
    Unsharing, erasing or taking the song off the lineup sends them a tombstone.
    The ink stays on the device without a group, on a bundled hymn the server has not heard of (it goes up once a lineup saves the hymn and the song takes the server's id), and on a Plus owner's own songs, since `PUT plus/songs` carries a song's chart and not its drawings (a follow-up).
    Pencil draws with Draw off (`drawingPolicy` pencil only and a hit test that lets fingers through to the chart); a finger needs Draw on.
    **Undo, Redo and Clear (PLS-461):** the app keeps its own steps (`Domain/InkSteps.swift`, `Store.inkSteps`, one `InkSteps` per song, key, capo and view, written only by `Store.keepInkSteps`, at most 50 each, not saved, never sent) rather than Apple's undo, which a relayout on turning the phone forgets; each step goes through `setInk`, so it syncs as any other change.
    A key, capo or view change keeps each place's steps; they all end when the song page closes, and one place's steps no longer apply once its drawing changes from elsewhere.
    A step keeps the layer's current Share setting, and shares it again only when it brings back a shared drawing that Clear had taken away, whether or not its note has left the server yet.
13. **Delete or archive a song (PLS-277, PRD 6.1 B):** from Library or the song page, a leader can delete a group song and anyone can delete their own, or a group song the server never took, which only their phone holds (`SavedState.mayRemove`).
    A song a date's lineup or the Just me setlist uses is archived instead: the app hides it from the library but the setlist keeps playing it.
    A phone keeps every archived song it reads, for the open group (`SavedState.applyChanges`) and the others (`applyParkedSongs`), and no list shows it: the server sends the song once, and a date that plays it may come in a later answer, such as one published after the song was removed.
    An app from before this rule dropped such songs, so once per group (`SyncState.removedSongsRead`) a pull leaves `since` out and reads the whole group again (`SyncEngine.pull`), which brings them back.
    `SyncState.plannedValuesRead` asks for the same whole read once, for the key, tempo and time of each date, which an older app dropped where they were the song's own.
    Deleting an own song frees a place under the 30 free songs and, with Plus, syncs to the other devices so it never comes back.
    `Store/Store+JustMe.swift` holds `removeSong(_)`, which answers whether the song was archived.
    A song removed for good, here or by a Plus sync row with `deleted: true` for an own song held here, leaves nothing under its id (`SavedState.forgetSong` in `Sync/SavedState+Sync.swift`: settings, saved versions, ready mark, team tempo, drawings and line notes), so a new song that gets the same id from its title or CCLI number starts clean.
    Only Save as a new song, in a song editor or Edit chart that was open on that song, gives a new song what was on it (section 6, `Store.saveAgain` and `Store.saveAsNew`).
    **Sync:** own songs that this device deleted are stored in `SavedState.deletedOwnSongs` with the time, and sent in `ownSongsForSync()` as `OwnSongDTO` rows with `deleted: true`; a song the server still has comes back only if this device deleted it later (`mergeOwnSongs`).
    A group song's deletion goes through `OutboxOp.removeSong(id)` (`Sync/SyncEngine.swift` `sendRemoveSong`).
    The person's settings, notes and drawings on it that still wait go first, since an archived song keeps them and a song whose removal the server refuses shows again.
    The app tries to delete it with `DELETE /churches/{id}/songs/{id}`; if the server answers 409 (in a lineup), the app archives it instead with `PUT` and `archived: true`, so it leaves the library and the lineup keeps playing it.
    When the server refuses that archive because it holds the leader's own last save, whose answer was lost, the app sends the archive again on the version that save made, with the leader's last words (`SavedState.takeOwnSave`).
    When it refuses that archive over a teammate's newer version, the removal ends and the phone keeps their copy: still in the library, it is a refused change like any other (section 6), so the song shows again and Settings says so; already archived by them, it stays only for the dates that play it.

---

## 10. Stage mode, Focus and pedals

- `UIApplication.isIdleTimerDisabled = true` while the app is on screen, stage mode included, so the screen never locks while someone plays; auto-lock returns once the app goes to the background.
- Page turns: swipe, tap zones, and hardware keys through SwiftUI key handling.
  Bluetooth page turners send arrow or page keys.
- Leaving stage mode takes a deliberate gesture, so a bumped screen never exits (PRD section 7.3).
- **One run (`StageRun`, `Screens/Stage/StageSession.swift`):** a run pins its date and songs when it starts; a request while one plays is refused.
  A request that finds no songs to play (an empty lineup or setlist, from any button, the Shortcut or the widget) is refused too, and an alert, "No songs to play yet", says why (`RootView.startStage`).
  Every start first waits until no alert, sheet or full-screen page is still on its way up or down, and a set that begins closes a sheet or full-screen page that a page opened over itself (`Panels`).
  iOS shows no second one while the first still opens, and on an iPad none of the root's while a page's own is up, so the set would count as playing with nothing on the screen; after a start over an alert that was still opening, the app could show no other until it started again.
  A form of the root's (`plForm`) gives way to the set and is back after it.
  For up to a second after a tap on Share, iOS does not say that its share sheet is coming, but it refuses every other page, so a start first asks it to show an empty one nobody can see and waits while it refuses.
  The set's page is then handed to iOS in the same step as the start, so that little can get in between: SwiftUI never asks again for a page iOS refused, and counts it as up.
  After the start the app looks whether the page is in its window (`StageCover`).
  When a share sheet or a page's own sheet still got in between, the app closes it and shows the same page itself, outside SwiftUI's own cover; a set that cannot be shown after three tries ends, so it never plays unseen.
  Home's This week card plays that card's date, not This Sunday's.
  When the lineup changes under it (a sync, a leader's edit), the run follows at once and the song on screen stays on screen wherever the lineup moved it (a song in the lineup twice keeps the copy nearest its old place), with its page, click and recording; a song that is gone gives way to the one now at that place.
  A lineup left empty keeps the pinned songs, and only the hold exits.
- **Follow the leader (PLS-304, PRD 6.3; `Screens/Stage/LeaderFollow.swift`, `FollowState.swift`):** on a published date of a group, a run gets a `LeaderFollow`, which owns one `FollowState` value (listening, following, stepped out, leader gone, leading offline, leading, ending; listed in `ios/PraiseLineup/.architecture.json`).
  `FollowState.handle(_:)` makes every move and answers with effects (send, jump, queue the end); `LeaderFollow` asks the server and runs them.
  **Who leads:** the first leader in leads.
  A leader whose group role is leader asks once when stage mode opens: with no fresh position they lead and send the place they opened on; with one, they follow it and see **Lead the team** beside the pill, which sends their place and takes the lead.
  The server keeps who leads, by sign-in: `GET` answers `mine`, and `PUT` takes `lead` (`turn`, or `tap` with `tapAge`, the seconds since the tap) and answers 412 to a turn while another leader holds the lead, and to a tap made before that leader took it.
  A leader who leads keeps asking, and on a 412 or an answer with `mine` false they step back to following, so the last tap on Lead the team keeps the lead when another leader's exit, or a turn or a tap that waited on their phone, arrives late.
  `tapAge` is measured when the phone sends, so a tap that is slow on its way counts as made later by that time, and can take the lead from a tap made after it.
  A server that answers no `mine` (one without this) is read the old way: a position they did not send means a later leader took the lead.
  A leader whose first ask failed sends nothing on opening: only their next real turn.
  Opening stage mode sends nothing when another leader leads, and a leader who reopens before their own end was sent takes the end back (`Store.cancel`) and carries on without sending.
  A leader who leads sends each song and page they turn to (`PUT churches/{id}/sundays/{id}/live`, body `{songID, index, page, lead, tapAge, run}`; one position kept), one send at a time, retrying while offline; only the person's own turns (`StageSession.moves`) are sent, never a move the leader made for them.
  **The end:** when a run that led ends, `OutboxOp.liveEnd(sundayID, run:)` is queued, after any send already on its way, and sent as `DELETE` on the same route when the network allows, so it survives no network and a relaunch (a 403, 404 or 409 counts as done, but in a blocked group the end waits until the block ends).
  The server removes only the caller's own set, so an end that arrives late leaves the next leader's.
  A position and an end both name the run of stage mode they belong to (`LiveRun`; `run` in the body, `?run=` on the `DELETE`), and a server that reads it ends a set only when the two agree or one of them names none, so a leader's own late end leaves the lead they tapped for since.
  The server does not read it yet ([#1505](https://github.com/rojcarranza/praiselineup/issues/1505)): until then it ignores the name, and the caller's own late end also ends that lead.
  A new run on the date takes a waiting end back and goes on under its name.
  A leader who only followed leaves nothing to end.
  Every other phone, and a later leader, asks `GET` on the route every 2 seconds and moves its `StageSession` (`jump`) to the same song (the copy nearest `index` when the lineup differs) and page (trimmed to this phone's last page: another phone fits its pages by its own text size and part).
  A position whose `updatedAt` is over 4 hours old is ignored.
  **Stepping out:** a person who turns a page inside the leader's song keeps following (the leader's next turn moves them again); moving to another song steps them out until they tap Rejoin the leader.
  With no leader yet there is nothing to step out of, and a leader who comes later is followed.
  Pills in the top bar (Leading the team, Following the leader, Rejoin the leader, Lead the team) take Offline ready's place, so the bar never wraps and moves the chart, and show only once the server has answered.
  Leading the team shows only while sends reach the server, and a teammate's go again once the server holds no fresh position (the leader ended the set), so with no network, no route (404) or no leader stage mode is exactly as before.
  Just me, drafts, dates the server does not know and passed dates (a practice run: `RootView.startStage` builds no `LeaderFollow` for it, since building one as a leader takes back a queued end, and `StageRun.joinLeader` refuses one as a backstop) have no follow, so a leader practising a passed date sends no turns and queues no end; its top bar shows Practice in place of Offline ready.
  The route is the backend's (backend PR #138; songID is 1 to 64 characters, index and page 0 to 999; a leader on a date never published gets 409, a member 404): a server that has not deployed it answers 404 and nothing follows.
  Not yet built (needs the setlist's published-with-edit-waiting state, PLS-492 change 21): a leader whose edit returned the setlist to draft on their phone gets no follow.
- **Focus filter:** a `SetFocusFilterIntent` named "Stage" (named "Worship" until PRD round 10).
  When the person's Stage Focus is on, the app opens to stage mode and hides feed badges; the Focus state is persisted and automatically expires after 12 hours to prevent indefinite persistence if the app crashes or the Focus fails to turn off.
  Apps cannot turn a Focus on (source 4).
- **One-time guided setup:** a screen walks the person through a Shortcuts personal automation, "When PraiseLineup is opened, set the Stage Focus on" (Inference: uses the standard Shortcuts app trigger and Set Focus action).
- **Shortcut:** an App Intent, `OpenStageIntent` ("Open stage mode"), is also an App Shortcut, so it shows in Shortcuts, Spotlight, Siri and the Action button with no setup.
  It opens the app and asks for stage mode; stage mode plays the same songs as the Stage button on This Sunday (the church's lineup, or a Just me player's setlist) and needs no network.
  A person still on first run has no songs, so the request ends there.
- **This Sunday widget:** the `PraiseLineupWidget` extension (small and medium) shows the date and the lineup's songs with their keys.
  It reads one file, `this-sunday.json`, in the app group `group.com.rojcarranza.praiselineup`, which the app rewrites whenever This Sunday changes (`NextDateSnapshot`, shared by both targets) and then asks WidgetKit to reload.
  The widget has no sign-in and no network.
  A tap opens `praiselineup://stage`, which asks for stage mode like the Shortcut.
  A member sees the songs only once the leader has published the lineup.
- **Share a chord page (PLS-649):** the `PraiseLineupShare` extension (`com.rojcarranza.praiselineup.share`, same app group) accepts one web URL, one web page and text.
  Safari's preprocessing script (`SharePage.js`, `NSExtensionJavaScriptPreprocessingFile`) returns the page's title, address, selection, every `<pre>` or `<textarea>` block with the `data-key` it sits under, the page's text and its schema.org song details; Chrome hands only the link, which the panel loads in a hidden `WKWebView` and reads with the same script (a connection is needed; with none the panel says so and saves nothing).
  `SharedPage` takes the selection if the person made one, else the block with the most chord lines, writes the page's title, artist and key in as ChordPro directives where the block does not already state them, and reads the text with `SongImport.textCandidate` (the same reader as the song editor's chart box).
  The panel waits for Save, then writes a `SharedSongFile` (song and target) to `shared-songs/` in the app group, and remembers the pick when it asked where the song goes; a leader of one group is not asked, and the file names that group. It never opens the app.
  The app, on launch and each return to the front (`RootView`), adds each file with `Store.add(_:to:)`, through `inGroup(_:_:)` for a group that is not open so the open group stays open (a song for Mine, for a group the person no longer leads, or picked up while nobody is signed in goes into their own songs; a song the picked library already holds, by `SongImport.isHeld` against `Store.songs(in:)`, is skipped), deletes the file, and shows nothing.
  A group's song goes up at the next sync.
  The app keeps `add-to.json` current for the panel (`AddToSnapshot`).
  No feature switch: a share sheet entry cannot follow a server switch.
  The free-song check is not applied while payment is on hold.
- **Live Activity:** `StageActivity` (app) starts the "now and next" Live Activity when stage mode opens, updates it on each song change, starts a new one when the group's name leaves the screen (a sign-out with the person's own song on stage; iOS never changes a running one's name), and ends it when stage mode closes; `StageActivityAttributes` (shared by both targets) holds its state, and `StageActivityWidget` in the `PraiseLineupWidget` extension draws it on the Lock Screen and in the Dynamic Island.
  It also ends once stage mode has no song at its place in the set, as when a leader removes the person from the group during the set, so the Lock Screen never keeps a song that left the phone (issue #1524); a song that comes back starts it again.
  Updates run one after another, so the Lock Screen ends on the song stage mode shows, and launch ends any activity a stopped app left behind.
  Launch asks Live Activities nothing unless an earlier run started an activity (a mark in the app's settings, set just before the request and cleared once none can be showing): the app's first request to Live Activities makes iOS fetch a push-to-start token for it, and a token that arrives while the app is stopped makes iOS start the app in the background, outside any launch a person or a test asked for (issue #937).
  It needs no network and does nothing when Live Activities are off for the app.
  A launch with `-plDataRoot` (a UI test's) uses a stand-in that starts, reads and ends none, since an activity left on a simulator makes iOS open the app without that test's launch arguments (issue #1297).

---

## 10a. Languages

English and Dutch.
`ios/PraiseLineup/Localizable.xcstrings` holds the app's words and `InfoPlist.xcstrings` the permission texts; the widget has its own pair.
SwiftUI looks up literal text in the catalog by itself.
Words the app passes around as a `String` are either made with `String(localized:)` or handed to a design-system component, which looks the text up with `plLocalizedString`; a name or song title has no entry and shows as it is.
The four local packages (`ios/Packages/`) ask for their words with `String(localized:)` too, which reads the app's own bundle, so their words are kept in the app's catalog (and in the share extension's for the ones it shows), each marked `extractionState: manual` because Xcode's own extraction does not scan a package; `test_dutch_words.py` reads the packages' Swift against that catalog.
Counts use the catalog's plural variations ("%lld songs"), never an "s" glued on in code.
English dates keep the British form (`GroupDate.displayLocale`); another language reads dates in the phone's own language.
Songs, chord names, section labels and what people typed are never translated.
A translation names only the arguments its English source hands over, and numbers them (`%1$@`) to use one twice or in another order; `TranslationArgumentsTests` reads the shipped tables and fails on one that names more.
To add a language, add it in the catalog and to `knownRegions`.

**Switching language (PLS-325).**
The app has no switch of its own: Apple offers none, and a picker inside the app would leave the permission prompts, the widget and the notifications in the phone's language.
Settings has a **Language** row, in its own group after Appearance, that shows the language in use (`AppLanguage.currentName`, "English" or "Nederlands") and opens iOS Settings at PraiseLineup's page through `UIApplication.openSettingsURLString`, where iOS keeps the per-app Language choice and restarts the app in it.
`Info.plist` carries `UIPrefersShowingLanguageSettings = YES`, which keeps that choice on the page for a phone with one preferred language (unverified on a real phone: the key is known from a developer forum answer, not from Apple's documentation; and that the link lands on PraiseLineup's own page rather than Settings' first page is unverified on a real iPhone, the simulator opened the first page).
`SettingsRowsUITests.testTheLanguageRowOpensIOSSettings` owns the row.

**Every word has Dutch.** `ios/Tools/test_dutch_words.py` fails when (1) a catalog entry with words has no translated Dutch (the app's, the widget's and the App Shortcuts' catalogs), (2) a text the Swift code hands to a view, a button, an alert or a design-system component, or a word chosen inside a sentence, is not a key of the catalog (`%@` or `%lld` stands for each value), or (3) a Dutch text opens with a day or a word in small letters, where the English opens with a verb, and the code does not give it a capital with `plSentence` ("Optreden openen").
A name, a song title or a sample person on its `ALLOWED_ENGLISH` list, and the owner admin page and the design-system gallery, stay English.
It skips the package targets on its `TEST_HELPERS` list, which only the tests and the push check link, and fails when app code imports one.
A word that depends on the group's kind (church or band) is never glued into a sentence; each kind has its own whole sentence, so Dutch articles read right.
`ios/PraiseLineup/AppShortcuts.xcstrings` holds the Dutch App Shortcut phrases.

**Notification texts.**
The server's six pushes (backend `Sources/App/Push.swift`: new post, announcement or note; setlist published; someone can't make it; post reported; schedule changed; rota changed) are in the catalog with Dutch, one whole sentence per post kind and date kind, the group's name as the one argument (`NOTIFICATION_TEXTS` in the check lists them).
The English sentence is the key, so a push that still arrives as plain text, or from a server that has not changed, reads English.
The server sending them as `loc-key` and `loc-args` is the backend's second piece, started once this release is on phones; until then the server's own English words show.

## 11. Notifications and calendar

- **Push:** the app registers with APNs and sends its token to the server.
  The backend sends: lineup published, rota change, moved date, a reminder the day before a date, announcement, new post in my team, and a reported post to leaders.
  Each push makes the app fetch changes.
  Members mute each kind in Settings, except a reported post.
- **Church events (`GroupEvent`, `Store+Events`):** server routes `GET/POST churches/{id}/events` and `PATCH/DELETE .../events/{eventID}` (a band gets 404); `GET/POST/DELETE churches/{id}/calendar-link` answers `{path, token, createdAt}` (read by leaders and church admins, made and turned off by church admins).
  `/changes` carries `events` with tombstones.
  A new event is a local id sent with `clientID` equal to that id, so a lost answer retries safely; the outbox ops are `event` and `removeEvent`; a pull never overwrites an event with a pending op.
  A phone that pulled before it knew events gets from `/changes` only what changed after its cursor, so once per church (`SyncState.eventsRead`) a full refresh also reads `GET churches/{id}/events` and merges it with the same rules (`SavedState.applyEventList`).
  The push kind `event` carries `churchID` and `eventID` (no team) and is muted with announcements.
  Parked church groups keep their events too.
  `CalendarSync` writes each coming event as `<title> · <church>` with its place, 90 minutes long when no end is set.
  An event page reads `SavedState.lookup(event:)` (here, arriving, gone), the one reader of `SyncState.renamedEvents` and `removedEvents`: a New event notice that opens the page before the pull shows Loading this event with the sync line's reason and Try again, and says removed only for an event that was deleted.
  When the server gives a new date or event its id, `CalendarSync` moves the written Calendar event to the new key (`CalendarGroup.renamedKeys`) instead of removing and writing it again, so alerts and notes the person added there stay (for a group that is not open, that group's list for Home and Calendar is made again in the same step, `SavedState.listParkedDates`, so the event is never looked up under the old id); the Schedule's open cards and a running stage set read their date ids through `currentServiceID` too.
  A date's Loading page (`PendingPageCard`) shows the same reason and Try again.
  A new event's way to the church is one value on the event (`EventDelivery`, moved only by `GroupEvent.move(_:)`: queued, sending, sent, refused): an event the server turns down for good stays on its person's Schedule, Home and its own page marked Not sent, with Edit (which sends it again) and Delete (which only drops the phone's copy; if an earlier send did reach the server, the pull after the refusal lists that copy beside it).
  Somebody who no longer leads the church has no Edit, and still deletes an event of theirs that the server never took, since only their phone holds it (`Store.canDeleteEvent`).
  The event form holds back a title, place or note with a filtered word (`WordFilter.eventMessage`) before it is saved.
- **Calendar (EventKit):** when a member turns on "Add my services to Calendar" ("Add my gigs to Calendar" in a band), the app asks for calendar access and writes one event per service they are scheduled for, with the lineup name and their role.
  It updates or removes those events after a rota change.
  Updating needs full access; write-only access (iOS 17) may not read events back (Inference, check in R1).
- **As built (piece 7, `ios/PraiseLineup/Notifications`):**
  - Settings > Notifications asks for permission when the person taps Turn on, and mutes five kinds on the device: lineup published, rota changes, day-before reminders, announcements and team posts (every other post).
    The phone's token goes to `PUT /devices/{token}` with `environment` (sandbox in a debug build) and `muted`, again when the mutes change, and is removed with `DELETE` on sign-out.
    One value, `PushDevice` (no token, unsent, sending, sent, failed, removing), holds what the server knows of the phone: a failed register goes again when the app comes back, the sign-out `DELETE` is queued with the old session in memory until it lands or a later register takes the phone over, one for each sign-out still owed, and only then does the phone send `DELETE /me/session` for that session, since the server takes the unregister with no other; a register's answer counts only for the sign-in it was sent for, and an ended session or a deleted account sends nothing.
    While a person is signed in the phone keeps its token in user defaults (`NotificationSettings.pushToken`), so an app opened again can unregister before Apple gives this launch the token; an app opened signed out does not use it, since a backup may have brought it from another phone.
    While the app is open a muted push shows no banner, and while stage mode plays no push shows a banner or makes a sound (`PushModel.holdsStage`); every push, muted or not, runs a sync round, and a tap opens Home or Groups.
    The server's payload carries `kind`, `teamID` and, for a date, `sundayID`.
    `PushKind` (`Notifications/PushModel.swift`) reads `kind` once, with the server's raw values; `NotificationKind.of` (which switch mutes it) and `PushDestination.init` (where a tap goes) switch over it with no default, so a new kind does not compile until both are written, and a kind this build does not know is never muted and opens Groups.
    The Announcements switch also silences a new church event.
    `PushKindTests` read the server's saved payloads (`ios/PraiseLineupTests/PushPayloads/*.payload`, copied by `ios/Tools/sync_contract.sh`) and check each one's mute and destination (`PushDestination`): a `lineup`, `rota`, `unavailable` (Someone can't make it, muted with rota changes), `moved` or `reminder` push opens that date's own page (one that names no date opens Home), and a `report` push (never muted, sent to leaders) opens Members scrolled to the review list of reported posts.
    When the person is in several groups, the tap first opens the group that holds the date or the team, as a tap on Home or Groups does.
    A tap while stage mode plays waits until it closes, so a running set never moves to another group.
    `PushModel` answers the tap with the completion-handler form of the delegate method and calls the handler on the main thread: the async form called it from a background thread, and UIKit stopped the app as the tap brought it to the front.
  - The server sends `kind: lineup`, `kind: rota` and `kind: post` pushes, with the post kind in `postKind`.
    It keeps `muted` for each phone and sends that phone nothing of a muted kind, so a muted kind stays silent while the app is closed too (backend TECH-SPEC section 3d).
    The server sends through Apple with the key in Infisical (backend TECH-SPEC section 8), and `PushDeliveryUITests` proves a member receives each kind with the app closed, on request.
  - Day-before reminder (PLS-331): every evening at 18:00 in the server timer's time zone (Europe/Amsterdam), the server sends each person with a part on a published date that starts tomorrow one push, `kind: reminder`, when any of the date's songs is not marked Ready by them (backend TECH-SPEC section 3h).
    Its title names the date and the group ("Tomorrow's service in Sunday band") and its body only counts the songs ("2 songs not marked Ready yet").
    The payload lists the songs by id in `songIDs`, in setlist order, and sets `mutable-content`, so no song title goes through Apple.
    The `PraiseLineupNotifications` extension, a notification service extension in the app group, rewrites the body with the titles ("Not marked Ready: Amazing Grace and Holy").
    It reads them from `reminder-songs.json`, which the app rewrites whenever its songs change (`ReminderSongs`, shared by both targets, and `ReminderSongsFile`): the songs of every group on the server, open or parked, and nothing while signed out.
    A song the phone has no title for is counted ("and 1 more"); a phone that knows none of the songs shows the server's words.
    The words are English, like every push the server sends.
    Day-before reminders has its own switch, and a tap opens the date's page, as a moved date does.
  - Daily practice reminder (Today's practice, on for everyone since 0.6.0): a local notification made on the device, never a push, so the server knows nothing of it.
    Settings > Notifications has its own switch for it under Practice, off until turned on (turning it on asks for notification permission when the app has none), and a time.
    `PracticeReminder.plan` lays out the next 7 days and `SchedulesPracticeReminder` replaces the pending `practice-reminder-` requests whenever the plan changes or the app comes back, one plan after the other, so an older plan never adds reminders after a newer one took them away (issue #1523); its `kind: practice` makes a tap open the first tab (`PushDestination`), where a push of a kind this build does not know opens Groups.
  - Calendar: one event per upcoming service the person has a part in, titled `<team> · <parts>`, 90 minutes long, in the default calendar, with full access.
    Every group on the server is written, the open one and the parked ones (a parked group's services come from the dates sync keeps for it), so opening another group takes no events away.
    The events the app wrote are remembered on the device (service id to event id), changed in place after a rota change, removed when the part goes, and all removed when the switch is turned off.
    Only a church on the server is written: after Sign out, Delete my account or leaving a church the upcoming events are removed, and the sample schedule never reaches the calendar.
    Past services are left alone.
    When the person takes calendar access away in the Settings app, the switch shows Off with the reason and nothing is written; once access is back the app picks up where it stopped.
    A switch turned off without access keeps the written events and removes them once access returns (`CalendarLink`).
    Erasing the phone turns the switch off and keeps nothing of it, as on a new install: the services still to come are removed, now or once access returns, and past ones stay (`CalendarSync.forget`, section 7).

---

## 12. Feed moderation in the app

- A word filter before posting (`Domain/WordFilter.swift`, PLS-277): the New post sheet holds back a post or announcement with a filtered word (English and Dutch, whole words, look-alike symbols and stretched letters included) and shows a plain message that names no word.
  Profile holds back a name with a filtered word the same way (PLS-569, `WordFilter.nameMessage`).
  The server refusing one that slips past the app is a backend task.
- Post delivery (PLS-492 change 32, `Domain/Team.swift`): each post holds a `PostDelivery` (queued, sending, sent, refused, withdrawn) moved only by `PostDelivery.after(_:)` through `Post.move(_:)`; a feed saved before it reads a server id as sent and a local id as queued.
  Deleting a post that never went (waiting unsent, or refused) drops the post and its queued send, so no delete and no push goes out.
  A post whose send was started stays `sending` even if the answer was lost, so a delete after that is sent after it (the server may hold the post; the send is deduplicated by its client id).
  A post the server refuses for good (a 4xx) stays on its author's feed marked Not sent, with Try again (queues the send again) and Delete.
  A post the send renamed keeps its old id in `SyncState.renamedPosts`, so the post menu and its alert, which hold the id the post had when they opened, still delete, report or dismiss it (`SavedState.currentPostID`).
  Not done here: the 2000-character check in the sheets, and reconciling removed and reported with the server.
- Report and block from each post's menu.
- The leader's review queue in Members and teams: every open report the server holds for the group (`GET churches/{id}/reports`, read on each full sync), one post a row.
  Keep resolves the post's reports (`PATCH reports/{id}` with `resolved`); Remove deletes the post and resolves them; either takes back the leader's own report that has not gone yet.
  A post stays in the leader's feed while it is under report; only the reporter stops seeing it.
- A contact address in Settings and on the App Store page (rule 1.2, source 6).
- Posts never expire (task PLS-7, the captain's answer: "No Pray button and no expiry anywhere"); the author or a leader removes one.

---

## 13. Owner admin screens

- **As built (PLS-288).**
  The owner is the account whose Apple user id equals the backend's `OWNER_APPLE_USER_ID` secret; `/me` carries no owner flag.
  The app learns it by asking `GET /admin/config` once at launch, on coming back and on sign-in (`AppStatusModel.refresh`): 200 means owner, 404 means not.
  The answer is kept per account in user defaults so Settings shows the row offline, and it only decides whether Settings shows **Owner admin**: the server checks again on every admin route.
- `Account/AppStatus.swift`: `AppStatusModel` reads `GET /app-status` and keeps its running announcements, maintenance message, global switches and the owner's per-group switches (the oldest version served is not kept: the app learns it only from the sync's `426`, section 6) and offers `isEnabled(_:in:)` for the features that will follow a switch.
  `OwnerAdminModel` calls the `/admin/...` routes.
- **Feature switches, the rule (PLS-565 option B, piece 3).**
  A large, risky or unfinished feature merges behind a switch and reads it through `AppStatusModel.isEnabled(_:in:)` with the default `fallback: false`, so it is off until the owner turns it on, for the owner's own group first (the per-group setting beats the global one), then for everyone.
  Remove the switch and its check within two releases after it is on for everyone.
  Stage mode's existing behaviour is never put behind a switch, and payment code is left alone.
  A switch's minimum version, set in Owner admin, beats both settings: an app older than it reads the switch as off, in a group the owner turned it on for too (`Domain/AppVersion.swift` compares versions as the server does).
  Version 0.6.0 and older builds do not check it themselves, so a minimum holds on them only where the server sends the switch as off to an app that old.
  The last values read are kept on the phone (`plLastKnownSwitches` in user defaults) and used offline and at the next launch before the read finishes; a failed read keeps them, a 404 or a sign-out clears them.
  Switches reach signed-in people only: a feature for signed-out people uses a build-time switch such as `Payments.releaseEnabled`.
  Every switched feature is described in `docs/app-store/review-notes.md`, the one file pasted into Notes for Review, with a section each (a `## <switch>` section for a switch); `release.py notes-check` and `release.py upload` refuse a build whose code holds a switch with no section (Apple's guideline 2.3.1 asks for new features to be "described with specificity").
  **Two terms (PLS-822):** every upload is a *technical release*: the build goes to the people who get builds, and the features in it that are not finished ship switched off.
  Switching a feature on later in Owner admin is its *feature release*, and it needs no new build.
  A release with only fixes is a technical release with nothing switched off.
  The routine for turning a switch on is in `docs/RELEASE.md`.
  The switches the code holds (`release.py` finds them in the source: a `static let switchKey = "..."` is a remote switch, a `static let releaseEnabled` is a build-time one) are `licensed-catalog`, the licensed catalog (PRD section 8, layer 3; PLS-310), off until the owner has a licence deal, and the build-time `Payments.releaseEnabled` (false).
  **Turned on for everyone in 0.6.0 (PLS-1084):** the switches of chord timing, song parts, the libraries-first Library, song order, song progress, the practice loop and Today's practice were deleted rather than set to true, as the removal rule above asks, so these features show to everyone, signed in or out, whatever the server says, and a server switch row of those names does nothing (they stay in Owner admin's list until the owner deletes them).
  The features' parts, as built: Chord timing: each phone timing a song's chords from its recording by itself (PLS-706, PLS-767; `Listen/ChordTimingMachine.swift`);
    - Song parts: the song part buttons on the Listen strip and the chart's section names (PLS-786 piece 2; `ChordKit/SongParts.swift`);
    - The libraries-first Library (PLS-765; `Domain/LibraryHome.swift`, `Screens/Library/LibraryHomeViews.swift`);
    - the flat Library, one list under a row of chips, is deleted;
    - Song order: the order a song is played in as a guide under its title on the song page and in stage mode (PLS-750; `Domain/SongOrder.swift`, `Screens/Song/SongOrderStrip.swift`, `Screens/Song/SongOrderSheet.swift`): the chart's play order (`{x_order}`, `ChordProSong.order`) while it fits the chart, else the sections as written (a repeat as many times as its count says);
    - while a recording times the song the line reads the recording's order (`ChordTimer.timedChart`) and the sheet opens on it (`SongOrder.opening`), headed "As the recording sings it" until the person changes it, and stage mode shows the saved chart's order (the team's, else the written one);
    - a person who may change the song for the group (`canEditTeam`) reorders it in the Song order sheet, adds a section again or takes out an extra time of one, and Save writes it into the chart's text as a version of the song (`Store.saveSongOrder`), which syncs as any chart edit does, and takes the line out when the order is the written one, except when the sheet opened on a recording's order, where the written order is saved as a line so the click plays it (`SongOrder.setting(_:in:overRecording:)`);
    - an order that leaves a section out, a chart whose sections cannot all be named (`ChordTiming.isOrderable`), or a save over an order or sections that changed while the sheet was open (`Store.saveSongOrder`), is refused, and the Songbook's and the catalog's songs keep their written order;
    - the Display sheet's Song order switch hides it on every song, kept on the device (`DisplaySettings.showSongOrder`, on by default, erased by Start over);
    - while a recording times the song the line reads the timed chart's order (`timedChart`, the order the click and the chord light play), not the saved chart's;
    - Song progress: a person's private progress mark on each song (PLS-975; `Domain/SongProgress.swift`, `Screens/Song/SongProgressRow.swift`): Learning, Can play or By heart, kept in `SongPrefs.progress` and sent with the person's song preferences as `progress` after a pick ("" for a clear), shown as a label on Library and This Sunday rows and set at the end of the song page's chart with the practice tempo against the song's;
    - marking a song ready offers Can play (`SongPrefs.canPlayOffer`, kept on the device only) while the song is unmarked or Learning, and `SongPrefs.ladderReached` offers it when the tempo ladder reaches the song's tempo;
    - Practice loop: looping one section and the tempo ladder on the song page while its click or band plays (PLS-751; `Screens/Song/PracticeLoop.swift`, `Screens/Song/LoopPanel.swift`, `Screens/Song/SongClick.swift`, `Screens/Song/SongLoopControls.swift`): a tap on a section's tag offers Loop, and `MetronomeEngine.loop` plays the section's beats (`ChordTimeline.sectionBeats`) over, the band's ticks wrapped in `ClickPlayer.loopTicks`;
    - the ladder's tempo is kept as the song's personal practice tempo (`SongPrefs.practiceBpm`), never the team's;
    - stage mode never loops;
    - Today's practice: the Today's practice card on the first tab, its weekly goal and its daily reminder (PLS-751's plan; `Domain/TodaysPractice.swift`, `Domain/PracticeLog.swift`, `Domain/PracticeModel.swift`, `Screens/Practice/TodaysPracticeCard.swift`, `Screens/Song/PracticeLogging.swift`, `Notifications/PracticeReminder.swift`): `Store.practiceTarget` (`Store/Store+TodaysPractice.swift`) picks the next date's songs not yet marked Ready (with several groups, Home's next date whose songs the device knows: the open group's lineup or a parked group's kept rows; with no date, the songs marked Learning else the own setlist) and `TodaysPractice.songs` spreads them over the days left, one or two a day, the song played longest ago first;
    - the song page sends `PracticeLog.Event.played` every 15 seconds while the click or the band plays (a section loop plays through the click, so it counts) (`.logsPractice`), and a song counts for a day at 120 seconds;
    - the log (`practiceLog`, days kept 120), the weekly goal (`practiceWeeklyGoal`, 1 to 7, default 3), the reminder switch (`practiceReminderOn`, off) and its time (`practiceReminderMinutes`, default 18:00) are JSON and numbers in user defaults on the device, never synced and erased by Start over (`PracticeModel.forget`), and by the sign-in of another person than the one `practiceOwner` names (`PracticeModel.handOver`, which `AccountModel` calls at each sign-in and at launch); practice from before anyone signed in goes to the first person who does;
    - the reminder is a local notification, a week planned at a time (`practice-reminder-<day>`, `UNCalendarNotificationTrigger`) and planned again whenever the songs, the log, the dates, the choices or stage mode change, with nothing planned while stage mode runs (`PushModel.holdsStage`; a set can run past midnight, issue #1558) and any time in the 3 hours before a date left out; each trigger names the time zone it was planned in, so after a trip the reminder still comes at the moment that was checked (issue #1557);
    - `-plState practiceDays=<n>,played=<song id>` seeds the log for pictures and tests in a Debug launch.
  What each does, as it is shown to App Review, is in the review notes file.
  Switch states in a build are listed by `release.py upload` before the captain's yes and in the tag's message.
- **A new player's first songs (PLS-923, PLS-1074)** has no switch (`Domain/FirstSongs.swift`, `Screens/Practice/SongbookPicker.swift`): a new Just me start leaves the Songbook switch off and the person picks Songbook songs, kept on the device as `SavedState.songbookPicks` (Songbook ids in the order picked, erased by Start over), or adds their own, and a leader's picks become the group's own songs; the app no longer reads a `first-songs` server switch.
  Until the server stops starting new accounts with the Songbook on (PLS-1077), a new signed-in player, and a Just me player who signs in to a new account, still gets every Songbook song.
- Banners: `AppStatusBanners` sits at the top of every page Home opens (PRD screen 6).
  An announcement shows from `startsAt` until `endsAt` and closes for good on a phone once dismissed; the maintenance message shows while the owner keeps it.
  The minimum app version is enforced by the server's 426 (section 6).
- Owner admin keeps what it read apart from what it holds: a failed read of the maintenance message and minimum version leaves Save off (it would send two empty fields and clear the other value), a failed counts read says so, and the page names the minimum the server applies when it is stricter than the one set (`app-status`'s `minimumAppVersion`, which only the owner's page reads, on each load and after each save).
- Navigation: `AppNav` (`App/AppNav.swift`), made once for the app, holds where a person is on an iPhone and an iPad alike: the section, the first tab's pages and open song, the Library's pages, the tool and Settings.
  The tabs are Home, Library, Tools and Groups for everyone (`AppSection.title`, PRD 7.2); the saved values stay `sunday` and `team`, which `-plRoute` and the usage counts read.
  Home shows only what is next for the person and repeats no action of another tab, apart from the Play with others card on Practice (PRD 7.2).
  `AppPlace.after(_:_:)` (`App/AppPlace.swift`) is the one function every move goes through, and the machine is listed in `ios/PraiseLineup/.architecture.json`.
  The iPhone's stack (`phonePath`) and the iPad's columns (`padColumns`) are read out of it and hold nothing themselves, so turning a large iPhone or resizing an iPad window moves nothing.
  What each section keeps when it is left, and what sends it back to its first page, is in the comment on `AppPlace`.
  Every read checks the open song (`LineupPages.resolve`): it shows only while the setlist of the date it was opened from holds it, in the group it was opened in, by the id it goes by now, or while there is unsaved work on it (`Drafts`) that no other page would show.
  A song opened from no date, as Practice's are, and a Library song page show while a group on this phone holds the song, or while there is unsaved work on it.
  Another of the person's groups closes it even so: the words stay in the app's draft and show when the song is opened in its own group again.
  A song of a group the person is no longer in keeps its page while there is unsaved work on it, since they cannot open it again.
  Another first page of Home (a second group joined, the last one left) waits for unsaved work on the open song too (`AppNav.lineupHome`).
  Leaving a page asks first when unsaved work is on screen (`LeaveGate.request(_:)`), and only then; work out of sight stays in its draft.
  A page that no longer shows is then let go (`pagesLeft`), so a song put back on the setlist opens no page by itself.
  The song the iPad fills its chart column with is not pushed on an iPhone, since nobody opened it.
  A page that makes songs (Combine, a new song, an import review) carries the library it adds to in its route.
  `store.addPick` is the library a new song goes to: the last one picked in the Add song panel or by the plus inside a library, or the one a page that makes songs was opened for, which its save sets again.
  It stays set after a save, and is nil until the first pick and again when Add song opens with no library named, as from the plus on the Library's first page; `store.addTarget` reads as that pick, else as the one group a person leads when they are in no other, else as Mine.
  Combine songs works out from it where Save puts the song (`Store.newSongHome`, Mine for someone who does not lead the group), opens that group so its songs can be picked, and offers and saves only songs that may go there (`LibrarySong.mayGo(into:)`, asked again by `Store.saveMix`).
  Sign-out, and a phone that no longer knows who the person is (Start over, or their last group gone), send every section back to its first page; first run opened from inside the app keeps them, so closing it returns to the page it was opened from, such as Settings.
  The Groups tab's Schedule still pushes its own date and song pages, which this place does not hold.
- A leader's invite link is the live member invite of their team that expires last; with under a day left the app asks the server for a new one (`InvitePick`).
- `Screens/OwnerAdminScreen.swift` (screen 23): usage counts from `/admin/stats` (groups, active this week, people, published dates, blocked groups; practice sessions are not counted because the app sends none), announcements (post for 1, 7 or 30 days or until removed; remove), maintenance message and minimum version, feature switches (global, minimum version, per group by the owner's own groups or a pasted group id, delete), the licensed catalog and blocking a group by id.
  The licensed catalog section (`Account/OwnerCatalog.swift`) lists `GET admin/catalog/songs`, ended licences included, and adds a song from a pasted ChordPro chart with who licensed it, the owner's own reference and an optional end (`POST admin/catalog/songs`); a song's sheet ends its licence now (`PUT admin/catalog/songs/{id}` with the song as held and `licensedUntil` now) or removes it (`DELETE`, which the server refuses while a lineup holds the song).
  A server without the routes answers 404 and the section stays away.
  The server lists no groups for the owner, so a group outside the owner's own needs its id.
- Blocked group (PLS-492 change 11, the answer `kept-may-leave`): the server lists a blocked group with `blocked: true` (`GroupDTO.blocked`, private(set); `GroupBlock.after` is the one function that moves it) and refuses every route under it but leave and transfer with 403 and the code `groupBlocked` (`APIError.isGroupBlocked`; the app reads the code, never the status or the words).
  The phone keeps the group's rows and its unsent changes, shows the notice on every page Home opens and a line in Settings, sends nothing of the group (`SyncEngine` flush does not treat the code as a refusal, and a round of a blocked open group asks for nothing under it, only `GET churches`, whose 401 still signs the person out and whose 426 still asks for an update), and the person may leave it; a church admin whose phone never held the member list is not asked to hand over first, and the server's leave answer decides.
  What is in no group goes on in those rounds (`SyncEngine.syncBesidesTheBlocked`): the other groups' changes, the person's away dates and their settings on the starter songs are sent, and a full round reads the away dates (issue #1691).
  Only the server's list lifts the block, and the held changes then go up.
  An older server sends no flag: the group is not blocked.
- Tests: `AppStatusTests` (unit, canned server answers) and `OwnerAdminUITests` (a local server started with `OWNER_APPLE_USER_ID=test:<id>`, because the test sign-in stores `test:<id>`; run it with `TEST_RUNNER_PL_OWNER_ID=<id>` through `ios/Tools/with_local_server.sh`).

---

## 14. Analytics

- TelemetryDeck signals: screen opened, practice started, stage mode used, lineup published.
- Never song titles, post text, names or user ids.
- **As built (PLS-292).** `Analytics/Analytics.swift` posts to TelemetryDeck's HTTP intake with no SDK.
  `AnalyticsSignal` is a closed enum (`screenOpened` with a section name, `practiceStarted` with the tool (`songClick`, `backingBand`, the Tools `metronome`, `tuner`, and on the song page `loop` when a section is looped and `ladder` when its tempo ladder is turned on), the kind of group open (`justMe`, `band`, `church`) and the calendar days to the person's next date in any group as `none`, `0`, `1`, `2-3` or `4+`, from `Store.practiceContext` in `Analytics/PracticeContext.swift` (PLS-751 part 1), `stageModeUsed`, `setlistPublished`), so a call site cannot add a title, text, name or id.
  The person is the SHA-256 of a random number made on the install; erasing the phone (section 7) forgets that number and ends the session, so later signals count as a new install's.
  The app id comes from `PL_TELEMETRYDECK_APP_ID` (`ios/Config/TelemetryDeck.local.xcconfig`, written from Infisical by `ios/Tools/write_telemetrydeck_config.sh`, which `release.py upload` runs before each TestFlight build); without it nothing is sent, as in a device build from a clean copy of `main`.
  Tests and routed launches send nothing (a Debug build launched with `-plAnalyticsEcho <url>` sends to that address instead, under a stand-in app id, so `FirstRunUITests` can read the bodies), and like diagnostics a signal leaves the phone only while a person is signed in (Just me sends nothing to PraiseLineup, PRD section 10).
  The privacy label lists product interaction as collected for Analytics, not linked, not tracking.
- **Crash, hang, launch and disk-write reports (PLS-125 item 4, as built).** `Diagnostics/` subscribes to Apple's MetricKit, with no third-party kit.
  `DiagnosticsReport` keeps only crash, hang and disk-write diagnostics and launch and disk-write metrics from the JSON MetricKit gives, drops the person's region at any depth, and wraps them as `{kind, appVersion, payload}`.
  MetricKit nests each call-stack frame inside the one before it, two JSON levels a frame, and Foundation's JSON reader, in the app and on the server, refuses more than 512 levels.
  So a report keeps MetricKit's JSON whole down to 510 levels (`DiagnosticsReport.maxDepth`) and leaves any array or object below that empty: a call stack deeper than about 250 frames keeps its first frames, and its last kept frame's `subFrames` is `[]`.
  MetricKit calls the app on its own dispatch queue, whose thread has a 512 KB stack, while reading and writing the deepest report take a little over 1 MB, so `DiagnosticsCollector` makes the JSON and the report on a thread of its own with a 16 MB stack (issue #976).
  A report waits as a file in Application Support and goes to `POST /diagnostics` on the project's own server with no `Authorization` header, so it is anonymous.
  It leaves the phone only while a person is signed in (Just me sends nothing to PraiseLineup, PRD section 10), in the background, and never blocks stage mode.
  The server must answer 2xx to keep it, or 400, 404, 413 or 422 to drop it; any other answer keeps it for the next launch or sign-in.
  `PrivacyInfo.xcprivacy` names Crash Data and Performance Data as collected for App Functionality, not linked to the person and not used for tracking; and Name, User ID, Other User Content and Photos or Videos (the optional profile photo) as collected for App Functionality, linked to the person and not used for tracking (signed in only, the sign-in with Apple or Google account and the team's songs, setlists, dates, posts and notes).
  It declares required-reason APIs for user defaults, system boot time and file timestamps.
  See `docs/app-store/privacy-label.md` for the App Store privacy label, which must stay in step with `PrivacyInfo.xcprivacy`.
  The `/diagnostics` route on the backend stores each report and answers 202, as `praiselineup-backend` PR #32 describes.

---

## 15. Song file import (SongSelect PDF and ChordPro)

- **Add song › Import a chord sheet › Files** takes chord sheets of any kind, or whole folders, from the Files app (`Import/SongImport.swift`).
  The Files picker offers every file and folder (`SongImport.contentTypes` is `.item` and `.folder`).
  Files are read where they are, inside their security scope; nothing is copied.
- A file is read by what is inside it, never by its name (`SongImport.kind(of:)`, PLS-1190 part read-by-content).
  The first bytes decide, in this order: a `%PDF-` mark in the first 1,024 bytes goes down the PDF chain below, unchanged; `{\rtf` is an RTF file; the zip mark `PK` with a `word/document.xml` inside, in a file of at most 25 MB, is a Word file (a larger zip is a backup or stems, and is named as not read); a picture the system decodes (`CGImageSource` and a thumbnail decoded from it, so a file cut short is not one) goes to `PictureSheet`; anything else that decodes as text (UTF-8, UTF-16 with a byte-order mark, then Windows-1252, with no control bytes and at most 5 MB) goes to the text reader (`ChordsAboveWords.convert`, then `ChordPro.parse`).
  Only an `.rtfd` package, which is a folder whose bytes cannot tell it from one, is told by the system content type.
  The same sheet therefore reads the same under any file name, `.md`, `.csv` or none.
  An RTF file can hold a picture as raw bytes, whose number its `\bin` control word gives.
  The system's reader takes the braces among them for the file's own and can end the text there, with no error, so `RTFRawBytes` first writes those bytes as hexadecimal digits, RTF's usual form for a picture.
  A file in which the picture's group does not end right after its bytes, such as one cut off there, is named as not read.
  An RTF file, and the `TXT.rtf` that holds an `.rtfd` package's words, is read by the system's reader with its `expandedcolortbl` group renamed: the reader never comes back from that group when its last color is not closed, as in a file that was cut off there.
  A file that is none of these, an empty or damaged one included, is named in the review as **Not saved: this file could not be read**, and a text file with no chords as **Not saved: no chords found in this file**; neither is ever saved.
  Every entry of a picked folder is a candidate (hidden files, such as `.DS_Store`, are the only ones left out, and a folder inside a folder is named as one); the review counts those that are not chord sheets, so nothing is dropped in silence.
- The Add song logic is modelled in TLA+ (`proofs/tla/AddSongIntake.tla`, checked with TLC 1.7.4 on Java 21): 14 kinds of thing brought in 10 ways, one constant (`Detector`) switching today's logic and the planned one, and eight rules (the same thing is read the same however it comes; chords are never saved as words; nothing brought vanishes; nothing is left waiting; a picture song is saved only after its check page; a song goes where Add to stood on arrival; typed work is kept; only a chord sheet becomes a song) plus "every read ends".
  It also states R13 and R14 of [ARCHITECTURE.md](ARCHITECTURE.md), "Rules to prove", which `sh scripts/proofs.sh R13 R14` checks and replays on the app's import code.
  Each `AddSongIntake-*.cfg` beside it is one run, and `python3 ios/Tools/check_specs.py AddSongIntake` runs them all with the TLC release it pins ([state-machines/specs.md](state-machines/specs.md) lists every spec).
  The `today-*` settings break rules 1, 2, 3 and 6 as the app was before PLS-1190; the planned settings hold all eight in the model, which checks the design and not the code.
  The app holds rules 1, 3 and 8 for files; rule 2 now holds because the one song editor keeps the text as written and always reads it through `ChordsAboveWords.convert` then `ChordPro.parse` (`Domain/SongTextReading.swift`).
  Rule 6 holds because a new song's editor and Combine songs carry Add to in the route they open with, as it stood when their button was pressed.
  Add song reads the clipboard through the system Paste button (`Import/PastedClipboard.swift`: a PDF, then a picture, then text); a lone web address is not saved as it stands (rule 8).
  **Read this page** (PLS-1190 pasted-link): when the editor's chart box holds only a web address, typed or brought by Paste, the status line offers it.
  A tap loads the address on the device in the share panel's own hidden web view (`SharedPageWebView.read` with the link and the bundled `SharePage.js`, which the app target carries beside the share extension's copy), then reads the page as the panel does (`SharedPage.song`: the block with the most chord lines, `SongImport.textCandidate`, a complete chart only), and fills the title, writers, key and the chart box with it (`PageLinkReading`, `SongEditorDraft.fill`).
  Without a connection the page did not load, and a page with no chords gives no song: the line says so and the address stays in the box, and Save stays off.
  `PageLinkRead` holds the button's one state (idle, reading an address, failed for it) and moves only in `handle(_:)`.
  Typed work is never replaced without the tap (rule 7): the page replaces the address only while the box still holds exactly that address; a box typed in while the page loads drops the reading, and a title, writers or copyright line already typed are kept, the page filling only empty fields.
  Nothing is sent but the page's own request, and the share panel is unchanged (`PageLinkReadingTests` reads saved pages in a real web view, `PageLinkReadTests` holds the button's moves and the fill, and `EditorUITests` reads a served page in the app).
  The tests of this section's reader pin rules 1, 3 and 8 (`SongImportContentTests`); the model checks which reader is picked and what happens next, not how well a reader reads.
  A folder is read several files at once, one per processor core and at most eight, each file exactly as it reads on its own; the review lists them in the folder's order and the overlay counts them one at a time, in order.
- The simulators tasks share on one Mac (`ios/Tools/task_simulator.sh`) have a spec in TLA+ (`proofs/tla/TaskSimulators.tla`) for eleven rules: at most two run at once whichever apps they are of (R15 of [ARCHITECTURE.md](ARCHITECTURE.md#rules-to-prove)), a simulator a run's program is using is never shut down, one `up` booted stays booted until `down`, a run keeps its place in the line also when it has to wait for the Mac's processors and memory, its simulator does not boot, or it was stopped while it waited and is run again within the hour, a task takes no second place while another task waits, a run whose simulator is still booted joins the line then too, a run that waits for the processors and memory while its simulator only waits has a turn in the line, as that simulator is shut down meanwhile, runs never all wait for each other while a place is free, only one run at a time uses a simulator, a command inside the Mac's line for processors and memory, put there by hand or started for a task's second simulator by a run that holds them, never waits for a simulator, and a run that had to wait again ends only once its program has run or its simulator did not boot in the last try either; `python3 ios/Tools/check_specs.py TaskSimulators` checks it.
- `Import/SongSelectPDF.swift` reads a SongSelect PDF's text layer with PDFKit: the title, writers and the `Key - E | Tempo - 125 | Time - 4/4` line from the header; sections, chords and lyrics from the body, in one or two columns, each chord placed over the syllable the sheet drew at the chord's left edge.
  A subtitle, composer, lyricist or original key the sheet names under its title ("Original key: E") is kept as it is from a text sheet, and a tempo as printed.
  Each further line there without a name, such as more writers or "(based on the recording by …)", is kept in the song's subtitle, since the sheet does not say what it is.
  Bar grids (lines with bar marks and chords on their beats) are recognized and stored as structured bar rows, so they render with one box per bar and wrap as boxes, not as runs of "/" and "|" chords.
  The copyright, the CCLI song number (`CCLI Song #` in English sheets, `CCLI Lied #` in Dutch ones) and the licence number from the footer end the song even when another document follows in the same file.
  A sheet can print that footer on every page: the song is read on to a next page with chords over words whose own footer has the same CCLI number, or the same line with the song's title.
  A reading is complete with a title, a key and chords; the CCLI number and copyright are not required.
  A PDF without SongSelect's CCLI footer goes through the pasted-chart reader instead, and pictures of chord sheets (PDF or image files) are read by `Import/PictureSheet.swift` with Vision text recognition.
  Anything unreadable (no text, no chords) is named in the review and never saved.
  A file read only in part is named, as in **Page 2 could not be read fully**, and not saved (`Import/UnreadPages.swift`):
  - A PDF read by its text layer has every page drawn with the text painted over, and what is left is looked at as a picture sheet is.
    A page whose text gave chords counts as unread when the rest holds chords over words; a page whose text gave none counts when the rest holds any chord, or writing the reader could make nothing of.
    A picture left by the text is read once while the app runs: every sheet of one source leaves the same logo.
    A chord row right over typed words counts too: a scan's text layer can miss a row, and chords can be written in by hand.
  - A page of a picture PDF, a scan or a picture file of several pages counts when it gave no chord and holds writing the reader could make nothing of.
    Writing is that when it stands in rows with no text read from them, when nothing on the page has an edge (out of focus), or when most of its lines stand on end (a page lying on its side).
    A page out of focus counts even when it gave some chords, once a word read from it no longer stands out from the paper: the reader then leaves chords with nothing to show for them.
    A blank page, words alone, a letterhead, a logo, a row of icons or the even shades of a cover is not.
    A small copy of the first page inside a TIFF, made for a file browser, is not a page.
  - A picture the text reader fails on counts as unread, never as empty.
  - A Windows vector drawing (EMF, EMF+ or WMF, packed or not), which the system cannot decode, is read for the text and pictures it holds (`Import/WindowsDrawing.swift`).
    One with chords, or one that is damaged or cut short, counts as a picture with chords; a logo does not.
  - A Word, RTF or RTFD file whose pictures hold chords over words is named **A picture in it could not be read**.
  - What follows the song's footer is left alone from where another sheet starts: at a CCLI number that is not the song's, or at a title on top, the song's own or one in larger letters than the rest.
    Before that, chords over words in the same column or on a later page are the song's own and were not read; a key line alone starts no sheet, since a song can change key.
    So another song after the footer with neither a CCLI number nor a larger title keeps the file from being saved.
  - Not found: chords missing from a picture page that gave some others, which the check page shows beside the picture for the person to compare, unless the page is out of focus as above; a blurred or sideways picture beside chords that are text; a vector drawing whose letters are drawn as outlines rather than text; a picture an EMF+ drawing keeps as raw pixels, as a drawing of its own or split over several records; a picture in a document of another kind the system cannot decode.
- `Import/PictureSheet.swift` reads a chord sheet that is a picture (a picture-only PDF, a JPEG, PNG or HEIC file, a photo from Photos, or the pages of a camera scan) on the phone with Vision text recognition: every word keeps its box, small marks the first look left are read again (tiles, then a second look at unread ink, then lone letters matched to chords already read), and the chart is built with SongSelectPDF's own line kinds and chord placement.
  On a picture every run of a lyric line starts a new word, so a space goes between runs even where their boxes nearly touch, as the words of a tall observation do (a PDF's runs can be syllables of one word, so the PDF reader keeps touching runs together).
  Readers measure lines differently: a Mac's reader gives a lyric line with descenders about 1.6 times a chord's height, and on a tightly set page can read a chord row, a lyric line and the next chord row as one observation.
  So an observation over 1.4 usual lines tall is cut into its words only when those words sit on two rows; one over 1.5 usual lines tall whose box holds two or more rows of ink is read again one row at a time, the rows marked as read again; one of words with no clear paper between its rows, 1.5 times as tall as the page's other lines of words, gives up the upper part of its box, so the chords there are looked for again; and a column gap must be at least half a line wide, so the spaces between words that line up down a typed page are never a column gap (`PictureSheetMacReadingTests` replays a Mac's readings).
  A few lines may reach across a column gap, one for every five that start just right of it and always at least one, so a title, a chord row written past the gap or a long handwritten line does not turn two columns into one; a line that starts a little left of the gap and goes on to its right belongs to the right column.
  A lone chord name more than twice as tall as the usual line and above every other chord of the page is a letter printed large in a corner, such as the key, and is left out; large chords further down stay (`PictureSheetRecordedReadingTests` replays the simulator's readings of two real sheets, both rules included).
  A crop's margin takes in the writing beside it, so a word read over one already read is dropped.
  Handwritten chords take a third look (`Import/PictureSecondLook.swift`), at single marks: the reader names words, so a lone letter over a lyric comes back as nothing and a handwritten D/F# as something else each time.
  Each mark still unread, and each word on a chord row that is no chord, is drawn three times side by side, twelve marks to a picture, once with the copies close together and once apart; it is named only when two copies are read alike and the two looks do not differ, and is marked as read again; a word they read as the first look did stays as it was, with no mark.
  A small figure raised beside a letter (A⁷, C²) is first brought down to the line at the letter's size, and a stroke at least 1.7 times as tall as its row's usual stroke is a bar line, which tells "D | C" from "D/C" (`Import/PictureInk.swift`).
  `Import/PictureMarks.swift` holds what a misread mark stands for: only a slash can stand between two note letters, and a major chord over its third (D/F#, E/G#, A/C#, B/D#) has one possible bass note, so "DIFH" is D/F#; a mark that two chords could be read as stays as it was read.
  `Import/PictureLayout.swift` holds what a row gives the chart: a section's name with chords after it, a run of chords joined by dashes, a row of bars with how many times it is played, and a playing note at a row's end ("4X", "8 sec", "KEY CHANGE") or on a row by itself ("(REPEAT)"), which becomes the line's note and stands under the line on the check page; and the columns, with a third one that starts part-way down under a section name of its own.
  Two runs of writing one over the other are never on one row, however close they are.
  `PictureSheetHandwritingTests` reads a drawn page with handwritten chords and holds the marks real sheets were misread as.
  The looks that need nothing from each other run at the same time (the whole page, its six tiles and the search for ink, then every unread cluster), and what each look adds is still decided in the order they once ran one after another, so a page reads exactly as it did then.
  At most four pictures are read at once in the whole app, however many pages or files are being read.
  Heading lines above the first section are dropped (the first is the title).
  The heading is the first page's top rows down to the first that names a section or holds chords in either column; on a two-column page they are read across the whole page before the body is split into columns, so a heading that runs past the column boundary, or carries the writers or tempo far to its right, keeps its words in the heading and none of them in a section.
  On a later page only a top row that is the title alone (with at most "(cont.)" or a page number) is dropped, so a page that starts mid-verse keeps its first line.
  The sheet's footer (the copyright line, the CCLI number and SongSelect's licence line) and everything below it in a column is dropped, never read as lyrics.
  A chord is marked as unsure when it was itself read again, changed by a repair or read on a line the reader was unsure of, and no other chord of its row is (issue #1429).
  The flag sits on each word and its letters (`PictureSheet.Word`) and stays with the chord until the chart is written, so the marks follow the chart's chords in reading order, also on a row with dashes or bar marks.
  Two chords read as one word ("CD") are both marked, since where one ends is a guess; of a run read as one word, only the chords a repair changed are.
  The reader says how sure it is of a line, not of a word, so every chord of a line it was unsure of is marked.
  A chord read wrong at the first look, with nothing to repair, has no mark.
  `PictureSheetUnsureMarksTests` checks every row of up to three words of eight kinds, and `PictureSheetRowWalkTests` the lines the reader was unsure of.
  A section name read with a digit for a letter ("So1o 2") is still a section name.
  **Add song › Import a chord sheet › Scan with the camera** opens Apple's document camera (`Screens/Library/DocumentScanner.swift`, VisionKit), which finds, flattens and straightens each page; the pages scanned together are read in order as one song, as a PDF's pages are, and the overlay counts them.
  The camera asks for permission on first use (`NSCameraUsageDescription`).
  The row shows only where the camera scan exists, so not on the simulator unless `-plScan` stands in.
  Nothing is uploaded or kept: only the chart text is saved.
  Every picture song opens on `PictureCheckScreen` (the picture beside the read chart, chords the reader was unsure of marked, Edit opens the song editor filled in) before the import review; nothing saves until Save.
  `PictureCheckWalk` keeps the walk's songs fixed as it starts, so "Check song n of m" counts every picture song; a song the editor saves is marked Saved in the review rather than In library, and Skip to review leaves the songs not yet checked in the review, saved with it (`PictureCheckWalkTests`).
  Measured on the two picture files of the Other Sources folder, before issue #1266: the typed sheet reads 118 of 118 chords on a Mac and in the simulator, none wrong, 11 sections; the handwritten photo 48 of 88 on a Mac and 31 in the simulator, none wrong there (the simulator's recogniser reads fewer handwritten chords).
  Measured on five real sheets with typed words and mostly handwritten chords (issue #1266, 512 chords counted by eye): 474 on a Mac and 448 in the simulator, 9 and 16 read wrong; the reader before that issue read 223 and 163, 21 and 9 wrong.
  On the same sheets the check page marks 183 chords on a Mac and 190 in the simulator; it marked 366 and 354 while one such chord marked its whole row (issue #1429).
  A page of handwritten chords takes about one and a half times as long to read as with that reader.
- One import runs at a time (`Import/ImportRun.swift`; `ImportRun.handle(_:)` makes every move, listed in `ios/PraiseLineup/.architecture.json`).
  The shell holds it, so it outlives the Library screen: a second import does not start while one reads or waits, and the reading overlay's **Cancel** stops the readers between files, photos and pages and drops what was read.
  The songs go to the add target (own songs or a group) picked when the import starts.
  A read that ends while an editor holds typed work, or while the person is in another section, does not open on top: a **Your import is ready to review.** bar (the tab bar's bottom accessory on iPhone, a card on iPad) offers **Discard** and **Review**, and Review asks the leaving question first when typed work is held (`ImportRunTests`).
- The review (`ImportReviewScreen`) lists one song per CCLI number: several keys of one song become one song in the first file's key, with the other keys named.
  Songs already in the library picked for the import are marked and not saved again, so importing the same files twice adds nothing.
  `Store.songs(in:)` is the one answer to what a library holds, for the review and the share panel alike, whichever group is open: a led group's songs, or the person's own, archived ones left out, and never the Catalog's or the Songbook's (`SameSheetTests`).
  An unsent song's id comes from its CCLI number or its title, so one sheet gives two libraries the same id: a new song takes the first free number after an id any library on the phone holds, a group hidden while the sign-in is ended included (`SavedState.freeSongID`), and the review compares ids without that number (`SongImport.sheetID`).
  A save of a song the open library does not hold goes to the group that holds it (`Store.add(_:)`, `SameSheetTests`).
  Save adds the new songs to `Store` with the writers, copyright, CCLI song number and licence as credits.
  On an iPhone the review opens over the page the Library holds, and Save closes the review alone (`AppPlace.Event.reviewClosed`): a song page under it shows again, on the song it showed, with what is unsaved in Edit chart or in Edit as text (`LibraryPagesOrdersTests`, `ImportReviewUITests`).
  A review the person goes back from with songs unsaved, or whose page goes with the sign-in, waits again behind the same bar with what was corrected in it (`ImportRun.Event.reviewPutAway`).
  Edit as text is a page the song page pushes itself, which SwiftUI closes when the stack's path grows, so that editor shows the review instead (`PLPageOver`).
- ChordPro files go through the ChordPro parser; the credits directives of section 9 become song fields and credits.
- The owner's church songs are the SongSelect sheets in the `SongSelect` folder of its Worship Chords folder (193 files and 140 songs when the import was built; the church keeps adding sheets), imported this way; nothing in Worship Lineup is read (PRD Q12), and the backend's `scripts/worship-lineup-import` is not needed for them.
- `SongImportTests` read that folder in place on the owner's Mac (`PL_WORSHIP_CHORDS` points elsewhere) and are skipped where it is absent.
  The owner's chord sheets that are not SongSelect charts sit in the `Other Sources` folder beside it, named once for the unit tests (`RealSheets.notSongSelect`) and once for the UI tests (`NotSongSelect.folder`); `PL_NOT_SONGSELECT` points elsewhere, and the tests that read it are skipped, naming where they looked, where it is absent or the run cannot list it (macOS has not allowed it iCloud Drive).
  A sheet iCloud Drive keeps online-only is downloaded when a test or the app in the simulator reads it, so the first read takes longer.
  No song file, lyric or chart from either folder is committed (CCLI licence).

---

## 16. Testing

| Layer | What | When |
|---|---|---|
| Slow unit tests | The slowest app unit tests (chart fits over every bundled song, the tuner over every tuning and recording, reading a picture-only PDF, every page with unsaved work against every group and sign-in change) are skipped unless `PL_SLOW_TESTS` names their group; `ios/Tools/slow_tests.py` holds each group's paths and names the groups a branch touches, and `tsan_unit_tests.sh` names all (`test_slow_tests.py`, `test_gate_unit_tests.py`) | When their code changes; full run |
| Unit tests on the Mac | A test that needs only a local package and the packages below it sits in that package's test target (`ios/Packages/<name>/Tests/<name>Tests`) and runs with `swift test` on the Mac, with no app and no simulator; a test that needs the app (the store, a screen, a helper in `PraiseLineupTests/Support`) runs inside the app on a simulator. `gate_unit_tests.sh` hands the picker's `-only-testing` arguments for a package's target to `package_tests.py`, which runs them as `swift test --filter` and stops a test that runs over the 60 seconds the gate allows, as xcodebuild does; its `--changed` run in the gate's `extra_tests` tests each changed package whole, unless the same gate already did (`test_gate_unit_tests.py`) | Every change |
| ChordKit unit tests | Fixtures for all 12 keys, slash chords, capo, Nashville, arrangement | Every change |
| FitLayout | The starter hymns laid out on iPad and iPhone screen sizes: whole sections, never below the smallest size, Auto is two columns on every screen (three on a display 900 pt wide or more where they give larger text, the third only where every chord line stays on one row), or one column where a word would break at the smallest size, a column would be under seven text sizes, one column needs fewer pages, or the second column would stay empty; checked over every bundled song on the song page and in stage mode | Every change |
| Song round trip | Every form a song can take, made up from a fixed seed out of the header lines, key names and chord kinds the app itself lists (`SongForms`): opened, saved without a change, kept and read back with nothing different, moved to every key and back, its notes, marks and drawings still in place, and its text cut short (`SongRoundTripTests`, on the Mac); the same songs as ChordPro, text, Word, RTF and PDF files, whole and cut short (`SongFileCases`, run by `proofs/cases/R14.sh`) | Every change; the files on every push |
| Domain unit tests | Role rules, expiry, sync ordering; the ones that need only `Domain` and the packages below it run with `swift test` in `ios/Packages/Domain` | Every change |
| Launch arguments | `AppDependencies.make()` reads `LaunchState` and `LaunchRoute` once and gives each type what it needs; by rule, no file outside `App/` reads them. A seed or stand-in compiles under Debug only (the two-group and large-church seeds also under `PL_SPEED`), and `check_archive.py` has a unit test (`test_check_archive.py`, `TestOnlyCode`) that an archive holding one fails | Every change |
| Fixed date | A Debug launch with `-plDataRoot` or `-plRoute`, no `-plTestSignIn`, reads `PLClock`: Wednesday 11 November 2026 at 09:00, running on from launch, so the UI tests' seeded Fridays and Sundays are the same on a weekend or at a month's end (`PLClockTests`, `FixedDateUITests`) | Every change |
| UI test launch | `UITestCase.launch(LaunchScenario)` is the only way a UI test starts the app; `check_ui_waits.py` (run by hand) fails a UI test file that sets `launchArguments` itself. Each test gets one data root (`-plDataRoot <id>`): its own UserDefaults suite and folder, read once by `DataRoot` (Domain) and handed to the store and every settings reader in `App/AppDependencies.swift`, so the code that reads settings needs no reset list and a choice made in one test never reaches the next (`LaunchContractUITests`). `ios/Tools/check_settings_reads.py`, run by hand, fails a new `UserDefaults.standard` or an `@AppStorage` on the standard defaults, which would escape the root; the uses from before it are on `ios/Tools/known_findings.tsv`, which may shrink but not grow. A relaunch in the same test keeps the root; `freshRoot: true` starts a new one. Every launch and relaunch reads the root back from `pl-idle` and fails at once when the app runs without it. `task_simulator.sh run` and the full run remove the app before the first launch (`ios/Tools/remove_app.sh`, or the full run's own step), which ends a Live Activity an earlier run left. A test presses keys through one helper (`KeyPresses.swift`) that sends a harmless key first and waits for the named effect; `check_ui_waits.py` fails a direct `typeKey`. A test waits for an element through one helper, `appears(within:)` (`ElementWait.swift`), which looks at once and then every tenth of a second; `check_ui_waits.py` fails XCTest's `waitForExistence`, which looks first after a second (issue #1293). A launch has a dead stand-in server (`127.0.0.1:9`) unless the scenario names one, and the pinned date. A test waits with `waitUntilIdle()` and `waitForSyncRound()`, which read the `pl-idle` element of Debug and Speed builds (saves, sync rounds and imports in progress), never a fixed sleep over 10 s (`check_ui_waits.py`, a lint step). The system's app icon is not in the root | Every change |
| Chart editing | Tap edits against the ChordPro typing would write; marks applied, transposed, reconciled and synced (`ChordEditTests`); Edit chart on an iPhone (`ChartEditUITests`) | Every change |
| PracticeAudio | Click timing drift under 1 ms over 10 minutes (offline render test); beat callbacks match the rendered clicks; the tuner's and the key finder's microphone taps run on the engine's own audio thread (an offline render in place of the microphone) | Every change |
| Import | The church's SongSelect folder read in place on the owner's Mac (193 files when the import was built; the church adds more): every file except five named ones a complete chart with every chord on its syllable, one song per CCLI number, importing again adds none, unreadable files named, reading the folder several files at once gives what reading one at a time gives, counted in order; a ChordPro file keeps its credits | Every change on that Mac; skipped elsewhere |
| Timing | Code that waits or measures time (the sync loop's pauses and its 5-minute full refresh) takes an `AppClock`; tests hand it a `ManualClock` and move it, so none waits on real time. A new test is written in Swift Testing (`SyncTimingTests`), with `@Test(arguments:)` where cases repeat, when the code under test needs no main actor. Code that needs the main actor is tested in XCTest or in a `.serialized` Swift Testing suite, because Swift Testing starts its tests together and each one's time limit runs while it waits for the main actor. A test of main-actor code keeps slow work that needs no main actor, such as reading a picture's text or making sound, off it (`ProgressRingTests`, `PadTests`). `ios/Tools/check_test_actors.py`, run by hand, fails a unit test file that uses XCTest and holds no main-actor test; the files written before the rule are on `ios/Tools/known_findings.tsv`, which may shrink but not grow. The existing suites are not converted | Every change |
| Load of a unit test | A unit test that spreads work over the cores does it through `BoundedParallel` (`ios/PraiseLineupTests/Support`): utility priority, no more processors than the run declared (`task_simulator.sh run --processors`, 4 when it declared none) and at most the core count minus 2. The chart fit test once held every core at full priority for about 150 seconds a pass and stopped the Mac's other simulators, most likely why two UI tests failed there now and then (issue #1263). `ios/Tools/check_test_fanout.py`, run by hand, fails a unit test that calls `concurrentPerform` itself | Every change |
| Server answers | The backend's `SavedAnswersTests` run every route the app calls and save the real answer as `Tests/AppTests/Contract/<route>.json` (ids, dates and tokens replaced by fixed stand-ins); `ContractAnswersTests` decodes the copies in `ios/PraiseLineupTests/Contract` with the app's own types, so a renamed or retyped field fails a test. After the backend records new answers, `ios/Tools/sync_contract.sh` copies them here, with the backend's saved push payloads (`Tests/AppTests/PushPayloads`) that `PushKindTests` read, and `--check` shows drift in either | Every change |
| App unit tests with no simulator | `ios/Tools/no_simulator_tests.sh` runs the app's unit tests on the Mac through simless, at one pinned commit, while a change is built; `.simless.json` lists the tests that need a simulator with their reasons (`check_no_simulator.py`, `test_no_simulator_tests.py`). It replaces no simulator run | While building |
| Slim task simulators | `ios/Tools/test_slim_simulators.py`: `task_simulator.sh` turns off the iOS services `ios/Tools/slim_profile.json` leaves out, with the SimSlim release `.simslim.json` pins, before each boot; it refuses another program, starts nothing when that fails, and leaves a `--stock` simulator as it is. The approved pictures, the App Store's pictures, `gate_unit_tests.sh` and the full run stay on stock simulators | A change to the scripts, the profile or the pinned release |
| Hot reload launcher | `ios/Tools/test_hot_reload.py`: `hot_reload.sh` fetches the stoke release `.stoke.json` pins, refuses a binary with another SHA-256, runs on the task's simulator and passes `totals` on without touching it; the engine and its exit codes are tested in the stoke repository | A change to the launcher |
| Hot session | A task may start a stoke session (`ios/Tools/hot_reload.sh`) when it expects five or more looks at one screen, and then checks every look in it; it is never evidence, so the screen's UI suite and pictures still come from a normal build. The report of a task that ran one ends with a Hot session line from `hot_reload.sh totals` (AGENTS.md, "Hot reload") | A task that expects five or more looks at one screen |
| Mac smoke check | `ios/Tools/mac_smoke.py`: the iPad app built for an Apple silicon Mac and signed with the Mac's development certificate, launched once for each page; `MacSmoke` opens every `plSheet` and `plFullScreenCover` panel, and a fatal error, an unfinished launch or a panel in the code that no launch opened fails it (`ios/README.md`). `ios/Tools/test_mac_smoke.py` checks the verdict | Full run on a Mac holding `mac-smoke-signing` in its nightly folder; by hand only when changing the check or chasing a failed Mac row of the full run |
| Random orders | `proofs/cases/app/random-orders.sh`: orders of changes to what a group shares and to a person's own notes, drawings, marks and settings, on three phones, two groups and a pretend server, on the app's own store and sync code built for the Mac; a phone with nothing left to send shows what the server holds, no accepted change is lost or undone by a save sent again, nothing of one group or person shows in another's, and a question comes only when two people changed the same song ([ARCHITECTURE.md](ARCHITECTURE.md#rules-to-prove)). A failure prints the seed and the shortest order. `proofs/cases/app/test_random_orders.py` checks the script | Every push, a fixed seed; full run, many more orders of a new seed |
| Pretend server against the real one | `proofs/cases/app/same-answers.sh`: every request of at least 500 random orders is asked again of a real server on this Mac with an empty database, and every answer has to be the pretend server's; a difference names the request. `proofs/cases/app/test_same_answers.py` checks the comparison | Owed by hand after a change of the pretend server or of `ios/Tools/backend-commit`, or the push is refused; full run, 1,000 orders of a new seed on the newest server |
| SyncStore | Outbox order, conflict prompt, offline reads, against the backend run locally with Postgres in Docker | Before each TestFlight |
| Data races | The app, unit-test and UI-test targets all build in Swift 6 language mode, so the compiler refuses a data race it can see. The unit tests' `SyncStub` route closures belong to the main actor, and the URL loading thread waits on the main actor to run each one. The full run adds `ios/Tools/tsan_unit_tests.sh`, the unit tests under the Thread Sanitizer (the packages' with `swift test --sanitize thread`; run again whole after a crash of Xcode's sanitizer itself, issue #1318; there the slowest chart fit test takes one bundled song in five, and the full run runs it once more on every song without the sanitizer, so either failing fails the run), and the backend's `scripts/test-tsan.sh` | Every change (compiler); full run (Thread Sanitizer) |
| UI tests | Stage mode with networking off; onboarding with an invite code | Before each TestFlight |
| UI tests on the iPad | While building, a change runs only the UI tests it adds or edits and its own screen's suite, on the iPhone 18 Pro and the iPad Pro 11 (`task_simulator.sh run --device "iPad Pro 11-inch (M5)"`); the rest of its list runs once on each after the code review passes (the `ios-tests` skill has the whole rule). The suites that run on the iPad are listed in `ios/README.md` | Before each such change merges |
| UI test minutes | A change's UI and speed tests stop at 150 minutes in all, both devices, repeats and builds counted, and the rest waits for the full run (issue #1298). `ios/Tools/ui_minutes.py` plans each run from the seconds in `ios/Tools/ui_test_times.tsv` and keeps the working copy's tally; `task_simulator.sh run` counts every `xcodebuild` its program starts (`ios/Tools/limited/xcodebuild`), refuses one that would go over and stops a UI test after 10 minutes. `ios/Tools/check_ui_times.py`, run by hand, fails a UI test with no saved time and one over 60 seconds on a device with no reason. The full run's summary says when a device's UI tests took over 10 percent longer than the saved full run (`test_ui_minutes.py`, `test_check_ui_times.py`, `test_nightly_ui_minutes.py`) | Every change that runs UI tests; full run |
| Speed baselines | Launch time, peak memory in stage mode, and stage opening time (`PerformanceUITests`, five runs each, every memory run in a newly launched app) against `ios/Tools/speed_baseline.json` (allowed slowdowns: launch +25%, memory +15%, stage opening +30%); the three tab switches (`testTabSwitches`, Speed build, large-church seed `groups=2,large=400`, signposts read with `XCTOSSignpostMetric`; +100% and never over 0.25 s); Library's first open and one letter of search at 2,000 and 5,000 songs (`testLibraryAt2000Songs`, `testLibraryAt5000Songs`, same Speed build; +100% and never over 0.5 s the open, 0.15 s a letter); Add from library's first open and one letter, and Just me's Build a setlist's first open, with the Songbook on (1,182 songs, `-showStarterSongs 1`: `testAddFromLibrary`, `testBuildASetlist`, same Speed build, signposts of `SheetTiming` and `timedSearch("AddSearch")`; +100% and never over 0.5 s the open, 0.15 s a letter, PLS-1116); a key typed into the song editor's title and one into its chart on a long song (Soldiers of Christ, Arise, 175 lines, in `-plState groups=2,large=200`: `testSongEditorChartTyping`, `testSongEditorTitleTyping`, same Speed build, signposts of `EditorTiming`; +100% and never over 0.1 s a key, issue #1209 and PLS-1183); each speed clone measures only once its own processes are quiet after its first boot (`ios/Tools/settle_simulator.py`), and once the Mac is free of other work, waiting at most 900 s (`ios/Tools/mac_quiet.py`; a Mac still busy is measured anyway and the row says why); `nightly_ui_tests.sh --speed-journeys <test>,<test>` measures only those, the same way (issue #1294); re-save the baseline after intentional performance changes, on the Mac that runs the full run and from several runs under its ordinary load (the numbers differ from Mac to Mac and with its load: launch time was 3.611 s on one Mac and 4.5 to 6.0 s on a 24 GB laptop; `ios/README.md` says how) | Full run; its own journeys for a change the `ios-tests` skill names |
| Full run | The list below the table | On request, before a TestFlight upload |
| Manual | Two accounts in one church; a Bluetooth pedal; a real Sunday at the owner's church; the device check in `docs/RELEASE.md` (sound, Spotify and Apple Music, sign-in and invites, microphone, camera scan, haptics, Bluetooth pedal and headphones, push, speed, battery and heat) | Each release; the device check on each TestFlight build |

The full run:
- A full-run stage fails when a test process died during it, even where xcodebuild failed no test (`crashed_uncounted` in `ios/Tools/nightly_summary.py`; the race-check stage has the exception above, and takes its check from `ios/Tools/gate_unit_tests.sh`, which fails the same way when run by hand).
- `ios/Tools/nightly_ui_tests.sh`, started by hand before a TestFlight upload and never on a schedule, tests the newest `origin/main` once if it has no result yet: the live sync tests, the two-person journey, the speed stage, an unsigned Release archive, its ids read from Infisical with the nightly's own read-only login (`docs/SECRETS.md`), checked for the ids, the live server address, the privacy manifest, the ChordDiagrams resource bundle with both chord shape files and their licence, the StarterSongs bundle with the starter songs, the three extensions and the two switches that must be off (`check_archive.py`, PLS-813 part 3), on a Mac whose nightly folder holds `mac-smoke-signing` the Mac smoke check (`mac_smoke.py`, about 15 minutes more), the random orders of a new seed (`random-orders.sh`) and their pretend server against the real one (`same-answers.sh`), both Thread Sanitizer stages, the chart fit on every song without the sanitizer and every UI suite on an iPhone 18 Pro, on the approved pictures' iOS version (`ios/ShotBaselines/ios-version`), and then on an iPad Pro 11-inch, one after the other (PLS-1154; `PL_NIGHTLY_UI_LANES=together` runs them at the same time), one simulator for each (`PL_NIGHTLY_UI_WORKERS`, default 1: a trial with two simulators for each put a 24 GB Mac's memory at the warning level for about 2 hours);
  - each stage shuts its simulators down when it ends, so two at most are booted at once (issue #795);
  - a run side by side took 4 hours 38 minutes to 5 hours 7 minutes in December 2026, and one after the other it takes longer, bounded by the total limit.
- The script fast-forwards a clean clone on `main` before a full run of it;
  - each run deletes its derived data when it ends, and a run older than 14 days keeps only `result` and `summary.md`.
- A finished full run that failed only in tests can be rerun on the same app code with a test-only fix from `main` (`--rerun`, `ios/Tools/nightly_rerun.py`).
- A failed run's `failures.tsv` (stage, test id, message; `-` for a failed stage that named no test), its comment on issue #690 with the failing test ids and the commits since that Mac's last passed run, and the commit status `nightly/full-run` on the tested commit let a fix task start within the hour (PLS-813, part 1);
  - a failed run also notes its failing ids in Infinitary's inbox (`infinitary-axi note`), which wakes the first mate.
    `release.py upload` reads `result` there, and on another Mac over ssh from `PL_NIGHTLY_REMOTES` or the `remotes` file in the nightly folder (`docs/RELEASING.md`).
- The speed baseline is recorded on one Mac, and a run on another Mac compares against the same file;
  - whether the other Mac's speeds fit it is unverified

---

## 17. CI and release

- Build configurations (`ios/PraiseLineup.xcodeproj`): Debug, Release and Speed.
  Speed is Release's settings plus `SWIFT_ACTIVE_COMPILATION_CONDITIONS = PL_SPEED`; only the full run's speed stage builds it (`PraiseLineupSpeed` scheme, `-configuration Speed`), and the archive builds Release, which never sets `PL_SPEED`.
  The seeds and stand-ins for pictures and tests compile under `DEBUG` only, except `seedTwoGroups` and `seedLargeChurch`, which also compile under `PL_SPEED`; `check_archive.py` fails an archive that holds any of their names.
  `AppDependencies.make()` (`App/AppDependencies.swift`) builds the objects from the launch arguments; no file outside `App/` reads `LaunchState`, `LaunchRoute` or `CommandLine` (section 16).

- Infinitary's own review and checks replace the no-mistakes gate (`AGENTS.md`, "Pushing"), and the sender runs the checks the change reaches by hand (`docs/CI-CD.md`) before pushing the branch to GitHub; `.githooks/pre-push` keeps `main` and `release/*` from being pushed to, and runs the stage and proof checks on the newest commit of each pushed branch once the project has them (`docs/CI-CD.md`, section 1).
  GitHub runs no checks on pull requests; its one workflow, `.github/workflows/close-batched-issues.yml`, closes the issues of changes Infinitary merges through a batch pull request (issue #737).
  There is no Xcode Cloud; releases are archived in Xcode and uploaded from the same Mac (PLS-311 plan A).
- The app has a version and a build number, one whole number such as `0.3.0 (7)`, that rises with every upload and keeps counting across versions, a version that `release.py status` proposes from the commit subjects since the last upload, a fix rule (a build testers have received closes its version; a fix is the next patch version and build), a `CHANGELOG.md`, What's New text in English and Dutch, and release tags.
  `docs/RELEASING.md` has the steps; `ios/Tools/release.py` does them.
  A release is a commit the full run passed, itself, or one that failed only in tests and whose rerun passed (`docs/RELEASING.md`, "Rerun what failed"; the run's `result` file, here or on a Mac named in `PL_NIGHTLY_REMOTES`, read over ssh): `release.py upload` (the newest passed commit on `origin/main`, or `--commit <that commit>`) makes a clean clone of it, stamps the next build number (the version is the one the commit's project file holds; `release.py bump` changes it through a pull request) (from the highest build tag on any branch) into the clone only, writes the Google and Spotify client ids and the TelemetryDeck app id from Infisical into the clone, asks for the captain's yes, archives, uploads nothing when the archived app's `PLGoogleClientID`, `PLSpotifyClientID` or `PLTelemetryDeckAppID` is empty, and after `Upload succeeded` tags that commit `vX.Y.Z-bN` and pushes only the tags.
  There is no release commit, so `main` keeps moving and no merge pauses; the What's New text merges ahead of time with the work and is read from the newest `origin/main`, and `release.py changelog X.Y.Z` drafts the change log after the upload.
  Before the yes it lists the feature switches the commit holds, and the tag's message names them (PLS-822); it refuses a switch with no text in `docs/app-store/review-notes.md`, as `release.py notes-check` does.
  A captain-typed override, written into the tag's message, builds a commit with no passed run; a release can be uploaded on any day (`docs/RELEASING.md`).
  `upload` builds only a commit on `origin/main` or on `origin/release/X.Y`, a branch that `release.py fix-branch X.Y` makes on GitHub (`gh-axi api POST`, since `.githooks/pre-push` refuses a push of `release/*` to `origin`) at the newest App Store tag `vX.Y.Z` of the line (its newest TestFlight upload when the line never reached the App Store), after the captain's yes on a card, when a released build needs a fix that cannot wait (while it exists, `upload` refuses an `X.Y.Z` build of a `main` commit that is not on it and names `X.(Y+1).0`; `status` names a branch a newer version has replaced); the fix merges to `main` first and is then copied onto a branch cut from it, checked by hand there and pushed with `git push origin <branch>`; the pull request's own text carries `Closes #<n>`).
- The app talks to the backend through its own `APIClient` (`ios/PraiseLineup/Account/APIClient.swift`).
  There is no generated client or pinned package tag; the app and server stay compatible through additive-only server changes and the server's minimum app version (a `426` answer).
- Releases: TestFlight internal (the owner's church, on the live server), then external TestFlight (interview churches), then the App Store with a phased release.
- Branches: `main` is the only long-lived branch.
  Each change is a task branch that its sender pushes after Infinitary's review and checks, whose sender opens the pull request against `main`, and that is deleted when the pull request merges (GitHub's "Automatically delete head branches", on in both repositories).
  `release/X.Y` exists only for a fix to a released build; there is no `develop` branch.
  `docs/RELEASING.md` has the rules.
- Feature switches ship code dark, then switch on per church; the rule, the two terms (technical release and feature release) and the review notes are in section 13, the turn-on routine in `docs/RELEASE.md`.
- Versions, change log, TestFlight, submission, phased release and rollback are in [RELEASE.md](RELEASE.md) (the runbook) and `docs/RELEASING.md` (versions).

---

## 18. App work with effort

Focused weeks are about 40 hours each (Inference).
Backend milestones B1 to B4 are in the backend spec.

| Release | App work | App focused weeks | With backend |
|---|---|---|---|
| R1 Your church on TestFlight | Sync and offline store (2 to 3); ChordKit (2 to 3); library, editor, song file import (3 to 4); charts (1 to 2); fit to one screen, columns, text size and appearance (1 to 1.5); song notes (0.5 to 1); lineups, rota and calendar (2 to 3); stage mode (1 to 2); metronome on every song screen, with beat lights and auto-scroll (1.5 to 2.5) | 14 to 22 | 19 to 29 |
| R2 App Store | Onboarding polish (0.5 to 1); admin screens (0.5 to 1); analytics, privacy texts, App Review (1.5) | 2.5 to 3.5 | 3 to 4.5 |
| R3 Practice and feed | Tuner (1); ready marks (0.5); feed and moderation (1.5 to 2.5) | 4.5 to 6 | 5.5 to 8 |

---

## 19. Technical risks

1. **Long calendar time at 5 hours a week.**
   Mitigation: three releases; R1 replaces the web app for the owner's church first.
2. **App and backend drift apart.**
   Mitigation: additive-only server changes and the server's minimum app version (a `426` answer).
3. **Audio timing on older iPads.**
   Mitigation: buffer scheduling on the audio clock; test on the team's oldest iPad.
4. **Offline edits collide.**
   Mitigation: song versions, a 409 answer and revisions.
5. **Slow first request after idle time.**
   Mitigation: stored data shows at once; sync runs in the background.

---

## 20. Project constraints

- Read `docs/PRD.md` and `docs/TECH-SPEC.md` first.
  They are the source of truth for scope.
- The backend lives in `praiselineup-backend`.
  Never write SQL or server code here.
  API changes start in its `openapi.yaml`.
- Never change the Worship Lineup repository or its database.
- Features call `Store`.
  Only the account and sync code call `APIClient`.
- Keep the session token in the Keychain only.
- No GPL dependencies.
  ChordKit must pass its fixtures before any chord change merges.
- Stage mode must work with networking off.
  Run its UI test before every TestFlight.
- Keep song credits (title, writers, copyright, CCLI) on every import path.
- No personal data or content in analytics.
- Never commit keys, song exports or CSV files.
- Style for docs: no em dashes, short sections, plain language.

For how to build and run tests, see `AGENTS.md`.

---

## 21. Open technical questions

- What is the oldest iPad the owner's team uses on Sundays?
- Does write-only calendar access allow updating events the app wrote?
  Check in R1.
- ~~GRDB or SwiftData for the local store, after a one-day spike?
  GRDB is the default.~~ Settled as built: neither.
  The store is one JSON file, `church.json`, written by `Store` (section 2).
- ~~How does a Just me player's device-only store move into the synced store when they buy Plus, and what happens to songs past 30 if Plus is refunded?~~ Settled in piece 6 (PLS-14): own songs sync as separate rows through `/plus/songs`, not through the church outbox.
  After a refund the songs stay on the device and the 30-song limit applies again to new songs.
- Which short name sits under the home-screen icon?
  It waits for the design team's proposal (PRD risk 8).

---

## 22. PraiseLineup: what the plan changes

The owner approved the plan on 2 November 2026 (PRD round 10, plan PRE-98).
Piece 1 (Just me) is built.
Each item names the build piece in PRD section 12.1 that does it.
The backend repository's own `docs/TECH-SPEC.md` still describes one church per person and no purchases; pieces 3, 5 and 6 update it with their server work.

- **Name (piece 1).**
  The display name is now PraiseLineup.
  The bundle identifier is `com.rojcarranza.praiselineup`; the Xcode project, module and targets are now `PraiseLineup` (type names such as `Store` stay).
  The repositories and code carry the new name.
  The Focus filter is "Stage" (section 10).
- **Just me (piece 1).**
  A person with no account gets a store for their own songs and setlists that lives only on the device.
  First run stops waiting for an account (today `App/RootView.swift:36` holds it until there is one).
  Up to 30 songs of your own; group songs and starter songs do not count.
  Traditional folk songs join the bundled starter hymns once their words pass a copyright check (since PLS-445 those first starter songs are in no list; see `ios/README.md`, `PraiseLineup/Domain`).
- **Paste (piece 2).**
  ChordKit gains a parser for chords-above-words text: a line of chord names alone sits over the next lyric line, each chord placed at its column; labels such as "Chorus" become section directives.
  Tests use public-domain chord sheets.
- **Two kinds of group (piece 3, server and app; built in task PLS-11 with the tables keeping their church names, migration M010 adding `churches.kind` and `memberships.part`, `GET /churches` returning each group's kind, and push texts New note and Setlist published).**
  The server's church becomes a group with a kind, church or band.
  Existing rows become churches through a migration that keeps them.
  Words, feed kinds and push texts follow the kind (PRD 7.7): a band gets announcements, notes and song requests, and "Lineup published" (backend `Push.swift:38`) becomes "Setlist published".
  `/me` returns every group the person is in, with its kind and the person's role, and whether they own Plus; today it returns only id, name and the age check.
- **Several groups (piece 4).**
  Today the app opens only the first church the server lists (`Account/AccountModel.swift:63` and `:73`) and keeps everything in one `church.json` (`Store/Store.swift:65`).
  The app (built in task PLS-12) keeps one store: every group's rows held the same way (`SavedState.groups` of `ParkedGroup`, `Store/Store+Groups.swift`), with the open group named by an id, so opening one moves the id and no row.
  Home and Library read all of them; sync works on the open group and refreshes only each parked group's dates and songs, keeping a parked song whose change or removal is still waiting in that group's outbox, or that the server refused and so never took, until it is sent again or deleted (`applyParkedSongs`), and leaving out rows it does not know while a new song's first save there is not answered; Settings and the sign-out warning count every group's waiting changes, this person's unsent away dates, the away days that wait for the first read, and each open song question (`changesToSend`: `waitingChangeCount`, and the away days that wait for the first read); a parked group keeps its archived songs, out of Library's lists.
  Adding your song to a group posts a copy to that group; the copy and the original never sync to each other.
- **Joining and leaving (piece 4).**
  Joining another group uses today's invite endpoints.
  Leaving calls `POST /churches/{id}/leave`, which the server already has (backend `Routes.swift:189-199`); `AccountModel.leaveChurch()` is called by the Leave sheet on a group's Members page.
  An only leader gets the server's refusal and hands over first.
  Leaving deletes that group's rows from the device and keeps the person's own songs.
- **Dates and sets (piece 5, server and app).**
  A date gets a kind (service, gig or rehearsal), a place and an ordered list of sets, each with a name, a length and its songs.
  Parts move from the fixed six in `Domain/Schedule.swift:16` to a list per group, with those six as a church's default.
  Stage mode walks the sets in order.
- **Plus (piece 6, server, app and App Store Connect).**
  One non-consumable StoreKit 2 product.
  The app reads `Transaction.currentEntitlements` at launch and listens to `Transaction.updates`; Restore purchase calls `AppStore.sync()` (App Store guideline 3.1.1, source 6).
  Buying asks the person to sign in first (Apple or Google), so the purchase belongs to an account.
  The app sends the signed transaction to the server, which checks Apple's signature and records it in the `entitlements` table the backend spec reserves.
  The server syncs a person's own songs only for Plus.
  StoreKit tests run against a local StoreKit configuration file; one sandbox purchase on a device waits for the owner's agreement on a card.
  The owner accepts the Paid Apps agreement and creates the product in App Store Connect.
  - **Free for now (PLS-320).** `Purchase/Payments.swift` is a build-time switch, off in every shipped build (`Payments.releaseEnabled`).
    Off: no 30-song limit, no Plus bar, count, sheet or Settings group, no Plus lines on sign out and erase, no App Store check at launch, and every signed-in account syncs its own songs (the server no longer answers 402).
    A later release that charges sets `releaseEnabled` to true; there is no server switch (App Store guideline 2.5.19).
    Debug builds turn it on for one run with `-plPayments`, and `PlusTests` and `PlusUITests` run with it on.
  - **As built (PLS-14, 3 November 2026).**
    Product id `com.rojcarranza.praiselineup.plus`.
    `Purchase/PlusStorefront.swift` wraps StoreKit 2; `PlusModel` buys, restores, listens for refunds and syncs own songs.
    Buy Plus signs in first (not signed in: nothing is bought).
    The receipt goes to `POST /plus/purchase`; the server's table is `plus_purchases`, not `entitlements`.
    A refund reaches the server when the app next sends its transaction (no App Store Server Notifications yet).
    A song carries `changedAt`; the newest copy wins.
    `Plus.storekit` is the local configuration file, attached to the scheme and used by `PlusTests`.
    `PlusTests` buy with the test session's `buyProduct`: on a new simulator, `Product.purchase()` in the launch that first loads `Plus.storekit` asks to sign in to a sandbox Apple Account and waits.
    A launch argument `-plStore ok|empty|offline` swaps in a fake store for pictures and UI tests.
    **Own songs (issue #78):** every round sends all of a person's own songs, split into requests of at most 512 KB and 500 songs, half of what the server takes (1 MB, 500 songs), and merges the last answer, which holds every song the server has.
    A refusal (402, 413 or any other answer that is not a success) shows under Plus bought in Settings as "Your songs did not sync." and why, and the other requests still go; no network says nothing; the next round that goes through clears it.
- **Unchanged.**
  Church features, the song chart, stage mode's look, Tools, ChordKit's transposing and the sync rules in section 6.

---

Built in task PLS-4 piece 9 (gigs, rehearsals and sets, M): a date has a kind (service, gig or rehearsal), a place and sets, each with a name and a length the leader types; the app shows the songs' total beside it, estimated at four minutes a song since songs carry no length.
A lineup song names its set.
The server keeps these on the Sunday row (migration M012) and the group's list of parts on the church (`PUT /churches/{id}/parts`); every new field is optional, so an older store or server still reads.
The parts list is saved whole, so the phone reads the group's record right before it sends one and joins the two (`GroupScope.sendParts`, `ListMerge`), as it does for away dates: a part another leader added or took off meanwhile stays so, and one that both added in different capitals goes once, as the server has it.
A list whose answer was lost is joined too and goes again under the key it had, so a server that took it changes nothing (`UnansweredSave`, `joined`).
The Date page, New date sheet and setlist editor are built from the wireframe and design-system components.
Stage mode keeps one flat song list and shows "Set 1 · Song 1 of 5" per song, with "After the break" before a set's first song.
`-plState band=1` starts a band with a gig and a rehearsal for pictures and tests.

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
