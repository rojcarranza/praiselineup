# The app's logic, written as TLA+ specs

A spec here describes one part of the app as a set of moves: a tap, a request that leaves, an answer that comes, comes late or is lost, a second phone, a sign-out.
The checker TLC then plays every order of those moves within small bounds, such as two leaders and three edits, and tries to break the rules the spec states.
A spec moves to `proofs/tla/` with the first [build plan](../BUILD-PLAN.md) piece that proves one of its rules, as [SongSync](../../proofs/tla/SongSync.tla), [FollowTheLeader](../../proofs/tla/FollowTheLeader.tla), [SetlistSync](../../proofs/tla/SetlistSync.tla), [FirstSave](../../proofs/tla/FirstSave.tla), [SessionGroups](../../proofs/tla/SessionGroups.tla), [PushRegistration](../../proofs/tla/PushRegistration.tla), [GroupContent](../../proofs/tla/GroupContent.tla), [DatesAndFeed](../../proofs/tla/DatesAndFeed.tla), [SoundSession](../../proofs/tla/SoundSession.tla), [TaskSimulators](../../proofs/tla/TaskSimulators.tla) and [AddSongIntake](../../proofs/tla/AddSongIntake.tla) did; [StageOffline](../../proofs/tla/StageOffline.tla) and [StageQuiet](../../proofs/tla/StageQuiet.tla) were written there, and the others are in this folder.
There, `R<n>.cfg` and `R<n>.broken.cfg` belong to `scripts/proofs.sh`, and `ios/Tools/check_specs.py` leaves them to it.
Each `.tla` file opens with its rules in plain words, where each comes from, the code it covers and what it leaves out.

A spec checks the design, not the code.
A rule that holds here can still be broken by code that does something else than the spec says, so each order that breaks a rule is also played on the app's own code before it counts as a fault.
A spec in `proofs/tla/` is tied closer: `scripts/proofs.sh` checks its rules and plays its orders on the app's own code, step by step.

## Run them

```sh
python3 ios/Tools/check_specs.py            # every run
python3 ios/Tools/check_specs.py SongSync   # one spec
sh scripts/proofs.sh R7 R8                  # the rules proved with FollowTheLeader
```

It needs Java 11 or later, and downloads the version of TLC it pins once.
Every run together took 33 minutes on a busy Mac, four at a time, with two of them stopped by the limit below; most of that is `AddSongIntake`, with four runs of ten minutes or more, and `SetlistSync`, with two.
Those two, `planned-with-member-two-edits` and `planned-two-leaders-two-edits`, make two changes to the songs beside a tempo, a key and a Ready, which the other runs try with one; they took 6 to 11 and 12 to 17 minutes.
`TaskSimulators` took about five minutes before its runs with two simulators for one task, of 0.9 and 1.5 million states, and with stopped commands (`TaskSimulators-rules-stops*`), of 2.2 and 2.9 million states, were added.
The two with stopped commands take about eight minutes each.
The script stops a run after 20 minutes and fails it.
On a busy Mac that can happen to the largest ones, `AddSongIntake-planned-two-things` and `AddSongIntake-planned-two-things-links`, which take about 12 minutes on a quiet one and took 23 on a busy one: run a stopped run again by name once the Mac is quiet.
Each `<Spec>-<run>.cfg` is one run, and its first line says what the run must answer; the script fails on any other answer and on no answer.

| The run's name starts with | What it shows |
| --- | --- |
| `planned` | The rules hold once the faults below are fixed. |
| `today` | The app as it is built: one run for each rule it breaks, and `today-other-rules` for the rules it keeps. |
| `broken` | A guard the app has, taken out on purpose, so the rule is seen to break without it. |
| ends in `reach` | The good outcome can happen at all, so the rules do not hold only because nothing moves. |

A change to code a spec covers changes the spec in the same pull request and runs it again.
A fix for a fault below also removes that fault's `today` file, and the fixed constant becomes how the app is built.

## The rules checked on each push

`sh scripts/proofs.sh` runs on each push, for each rule with files in `proofs/`: `R13.cfg` must hold, `R13.broken.cfg` must break the rule, and `proofs/cases/R13.sh` replays that order on the shipped code.
The replay runs every time; the two spec runs are skipped while a saved pass still holds, unless `--fresh` is given ([ARCHITECTURE.md](../ARCHITECTURE.md#rules-to-prove)).
Those two files use the smallest bounds that show the rule; the spec's other runs, which `check_specs.py` takes from both folders, check the same rules within larger ones.
The replay needs Xcode and no simulator: `proofs/cases/app/` is a Swift package that links to the app's own files.

## What the specs found

Each order below broke a rule in the spec and was then played on the app's own code in a unit test or a replay with a stand-in server, where it broke the same rule.
Each has an issue that holds the test or the order, or stands in the file of orders its row names.

| Spec and rule | What happens | Issue |
| --- | --- | --- |
| `SongSync`, AsksAboutOthers | Fixed: a save reached the server and its answer was lost, and the app asked the leader to choose between their own words and their own words. | [#1348](https://github.com/rojcarranza/praiselineup/issues/1348) |
| `SongSync`, RemovedSongLeaves | Fixed: a leader removed a song after the answer to their last save of it was lost, a date their phone had not read played it, and the song came back. | [#1390](https://github.com/rojcarranza/praiselineup/issues/1390) |
| `SongSync`, PhonesAgree | Fixed: a leader removed a song that a teammate had just changed and a date their phone had not read played: the removal ended, and the song was missing on that leader's phone until somebody changed it again. | [#1392](https://github.com/rojcarranza/praiselineup/issues/1392) |
| `SongSync`, NoUnseenOverwrite | Fixed: a leader saved a chord in Edit chart after a teammate saved a new tempo for the song: nothing was asked, and the old tempo came back for the team. | [#1485](https://github.com/rojcarranza/praiselineup/issues/1485) |
| `SongSync`, R3 | Fixed: a leader saved an order in the Song order sheet after a teammate saved another one while it was open: nothing was said, and the teammate's order was lost. | None; the order is in [`R3.sh`](../../proofs/cases/R3.sh) |
| `SongSync`, SaysRemoved | Fixed: the server refused a leader's save over a song a teammate had archived and no date played, and the question said the song had changed, so Use mine could bring it back for the whole group. | [#1705](https://github.com/rojcarranza/praiselineup/issues/1705) |
| `SessionGroups`, R9 | Fixed: a person who saved a group's song signed out and kept their own songs, and the song's saved versions stayed on the phone. | [#1496](https://github.com/rojcarranza/praiselineup/issues/1496) |
| `SessionGroups`, R11 | Fixed: another person of that group then signed in on the phone, which still held what the first person had saved of the song, and the song opened with the first person's capo. | [#1496](https://github.com/rojcarranza/praiselineup/issues/1496) |
| `OwnSongsStay`, R30 | Fixed: a person picked Mine for a new song and left one of their two groups before Save: the song went into the other group, and off the phone when they left that one too. | [#1508](https://github.com/rojcarranza/praiselineup/issues/1508) |
| `OwnSongsStay`, R30 | Fixed: a person saved a song to Mine from the share panel while the server had ended their sign-in: the song went into the first group that opened after they signed in again, and off the phone when they left it. | [#1508](https://github.com/rojcarranza/praiselineup/issues/1508) |
| `SetlistSync`, TeamSaveKeepsEdits | Fixed: a leader saved a tempo for the team before their phone had read another leader's setlist edit, and that edit was taken back. | [#1349](https://github.com/rojcarranza/praiselineup/issues/1349) |
| `SetlistSync`, TeamSaveKeepsEdits | Fixed: the same for a key saved for the team. | [#1367](https://github.com/rojcarranza/praiselineup/issues/1367) |
| `SetlistSync`, PhonesAgree | Fixed: a person taps Ready while a leader's change to that date is on its way, and their phone did not show that change until somebody changed the date again. | [#1350](https://github.com/rojcarranza/praiselineup/issues/1350) |
| `SetlistSync`, PublishCarriesEdits | Fixed: a leader changed the script note or the link while the setlist said Publishing, after the publish had left or its answer was lost: the team did not get it, and the badge went to Edited. | [`R4.txt`](../../proofs/cases/R4.txt) |
| `SetlistSync`, AtOnce | Fixed: a leader changed the sets of a published setlist before their phone had read another leader's publish of a note or a link: the server took the old note back and kept the new sets from the team. | [`R4.txt`](../../proofs/cases/R4.txt) |
| `SetlistSync`, AtOnce | Fixed: a leader changed the sets and the script note with no connection: both went in one request, and the team did not get the sets until the next publish. | [`R4.txt`](../../proofs/cases/R4.txt) |
| `SongSync`, R3 | Fixed in the app, and gone once the server reads the key too: a leader's change of a date, its setlist or an event reached the server and its answer was lost, another leader changed the same thing, and the first phone's repeat put the older words back. | [#1651](https://github.com/rojcarranza/praiselineup/issues/1651) |
| `SetlistSync`, TeamSaveKeepsEdits | The same for the sets, a tempo, a key, a script note and a link on a date. | [#1651](https://github.com/rojcarranza/praiselineup/issues/1651) |
| `SetlistSync`, TeamReadsPublished | The same for a publish: the repeat showed the team an edit another leader had made since and not published. | [#1651](https://github.com/rojcarranza/praiselineup/issues/1651) |
| `SetlistRefused`, EditReachesServer | Fixed: a leader changed a setlist before their phone had read that another leader took a song out: the server refused the save, and the change was gone from the phone at the next read. | The orders from `ben remove Holy` on in [`R4.txt`](../../proofs/cases/R4.txt) |
| `SetlistRefused`, PublishCarriesEdits | Fixed: a publish went on after the server refused the edit before it, so the setlist said Published without the leader's change. | The same orders, and those with `refused` |
| `GroupContent`, R16 | Fixed: a new week of practice reminders was on its way to the system when the person left the group: the older plan overtook the newer one, and its last reminders named the group's songs. | [#1523](https://github.com/rojcarranza/praiselineup/issues/1523) |
| `GroupContent`, R16 | Fixed: a leader removed a person while they played the group's set: stage mode emptied, and the Lock Screen went on showing the group's song. | [#1524](https://github.com/rojcarranza/praiselineup/issues/1524) |
| `GroupContent`, R16 | Fixed: a person signed out, or left a group, on a phone with no free space: the new lists for the widget, the share panel and the reminder could not be written, and the old ones went on naming the group's songs. Reading the code showed it; the spec left a full phone out, and now has one. | [#1593](https://github.com/rojcarranza/praiselineup/issues/1593) |
| `StageOffline`, R25 | Fixed: Home listed a new date of a group that was not open; stage mode had no songs to play for it, also with no connection. | [#1542](https://github.com/rojcarranza/praiselineup/issues/1542) |
| `StageQuiet`, R26 | Fixed: a sync during a set found a teammate's newer version of a song the person edited: the question about it closed stage mode and showed in its place. | [#1591](https://github.com/rojcarranza/praiselineup/issues/1591) |
| `StageQuiet`, AskedAfterwards | Fixed: Siri started a set over that question. In one try on an iPhone simulator iOS did not put the question back after the set, in later ones it did; the app now asks it again whatever iOS does. | [#1591](https://github.com/rojcarranza/praiselineup/issues/1591) |
| `DatesAndFeed`, R28 | Fixed: a person joined the group and got a part; the phone read the date before the members, and the part went on showing nobody. | [#1510](https://github.com/rojcarranza/praiselineup/issues/1510) |
| `DatesAndFeed`, R28 | Fixed: a person was made a leader, and a date another leader had not published yet never showed on their phone. Made a member again, they went on seeing it. | [#1510](https://github.com/rojcarranza/praiselineup/issues/1510) |
| `DatesAndFeed`, R28 | Fixed: a leader planned a date with no connection and lost the role first: the server refused the date, and it stayed with no Not sent mark. | [#1510](https://github.com/rojcarranza/praiselineup/issues/1510) |
| `DatesAndFeed`, R28 | Fixed: Home read a new time for a date of a group that is not open; opened with no connection, the group showed the old time. | [#1510](https://github.com/rojcarranza/praiselineup/issues/1510) |
| `DatesAndFeed`, R29 | Fixed: a leader removed a post with no connection and lost the role first: the server refused, and the post stayed hidden on that phone. | [#1511](https://github.com/rojcarranza/praiselineup/issues/1511) |
| `DatesAndFeed`, MineStays | Fixed: a person changed their part on a date and opened another group before the change was sent; the read of the first group put the old part back on Home and in Calendar. | [#1581](https://github.com/rojcarranza/praiselineup/issues/1581) |
| `DatesAndFeed`, MineStays | Fixed: a leader changed a draft date while an answer from a moment they were a member was on its way; it called the date deleted, and the change left the phone with the date, unsent and with nobody told. A change of the setlist went out as an empty one. | [#1692](https://github.com/rojcarranza/praiselineup/issues/1692) |
| `DatesAndFeed`, the outbox | Fixed: a leader changed a church event on a phone that had not heard that a teammate deleted it; the event left the phone with the change, unsaved and with nobody told. The same order with a date or a song did say so. | [#1721](https://github.com/rojcarranza/praiselineup/issues/1721) |
| `FollowTheLeader`, R7 | Fixed in the app, and the server's part is still to come: a leader left, opened stage mode again and tapped Lead the team while their exit was still on its way: the exit arrived, and nobody led. | [#1505](https://github.com/rojcarranza/praiselineup/issues/1505) |
| `PushRegistration`, R10 | Fixed: a person signed out while the connection dropped for a moment: the unregister was lost, the sign-in was ended all the same, and their pushes kept coming. | [#1498](https://github.com/rojcarranza/praiselineup/issues/1498) |
| `PushRegistration`, R10 | Fixed: a person opened the app again and signed out before Apple had given it the push token: no unregister was ever sent, and their pushes kept coming. | [#1498](https://github.com/rojcarranza/praiselineup/issues/1498) |
| `PushRegistration`, PushesFollowPerson | Fixed: a second person signed in while the first one's register was on its way, and the phone went on getting the first person's pushes. | [#1351](https://github.com/rojcarranza/praiselineup/issues/1351) |
| `PushRegistration`, R10 | Fixed: two people signed in and out within one slow register, and the first person's pushes kept coming to a signed-out phone. | [#1352](https://github.com/rojcarranza/praiselineup/issues/1352) |
| `SessionGroups`, OnlyTheirOwn | Fixed: an answer the last person asked for arrived after the next person signed in, and its groups, role and song settings became theirs. | [#1356](https://github.com/rojcarranza/praiselineup/issues/1356) |
| `SessionGroups`, SignInStays | Fixed: the server refused a late request of the last person, and the next person was signed out. | [#1357](https://github.com/rojcarranza/praiselineup/issues/1357) |
| `SessionGroups`, JoinedStays | Fixed: a person joined a group while an older list of their groups was on its way, and the joined group left the phone until the next full sync. | [#1358](https://github.com/rojcarranza/praiselineup/issues/1358) |
| `SessionGroups`, LeftStaysAway | Fixed: a person left a group while an older list of their groups was on its way, and the group came back to the phone until the next full sync. | [#1391](https://github.com/rojcarranza/praiselineup/issues/1391) |
| `AwayDates`, Kept and Reaches | Fixed: a person signed in with no group open, or before the list of their groups was read, changed their away dates; the first sync once a group opened put the older list back, and the change never reached the server. | [#1588](https://github.com/rojcarranza/praiselineup/issues/1588) |
| `AwayDates`, Kept and Reaches | Fixed: the server ended a person's sign-in and their away dates were changed before they signed in again: the change was filed under nobody and took the kept list's place, so it was gone after signing in, days still waiting to be sent among them. | [#1544](https://github.com/rojcarranza/praiselineup/issues/1544) |
| `AwayDates`, TheirOwn | Fixed before it was released: the server ended a person's sign-in while their away dates waited to be sent, and somebody else signed in on the phone: a day both had marked left the second person's list on the server. | [#1678](https://github.com/rojcarranza/praiselineup/issues/1678) |
| `AwayDates`, Reaches | Fixed: the owner blocked the group open on a person's phone: an away day they added or took off waited there until the block ended, their other groups heard nothing of it, and after a sign-in the phone showed none of their days. | [#1691](https://github.com/rojcarranza/praiselineup/issues/1691) |
| `AwayFirstRead`, NeverReplaces | Fixed: a person signed in on a new phone and added an away day before that phone had read their list; the phone sent its own list whole, and the days marked on another phone left the server. | [#1592](https://github.com/rojcarranza/praiselineup/issues/1592) |
| `AwayFirstRead`, NeverReplaces | Fixed: a person marked an away day on each of two phones before either had read the other's; the second phone sent its list as it was, and the first phone's day left the server. | [#1678](https://github.com/rojcarranza/praiselineup/issues/1678) |
| `AwayFirstRead`, Goes | Fixed: a person marked an away day and took it off again on one phone while another phone of theirs marked it too; the day came back with the next read. | [#1678](https://github.com/rojcarranza/praiselineup/issues/1678) |
| `SessionGroups`, NewerListStays | Fixed: a leader took a person out of a group while two lists of their groups were on their way, and the older one, coming last, put the group back until the next full sync. | [#1575](https://github.com/rojcarranza/praiselineup/issues/1575) |
| `SessionGroups`, JoinedStays | Fixed: a person left a group, was taken out and joined again before the leave was answered; the late answer took the group off the phone until the next full sync. | [#1678](https://github.com/rojcarranza/praiselineup/issues/1678) |
| `SongbookSettings`, Kept | Fixed: a person who began as Just me set another capo on a Songbook song after the server had ended their sign-in; the next sign-in put the older one back. The same for every setting, and while signed in with no group open. | [#1554](https://github.com/rojcarranza/praiselineup/issues/1554) |
| `SongbookSettings`, Reaches | Fixed: the same with no settings of theirs on the server yet: the capo stayed on that phone and never reached their other devices. | [#1554](https://github.com/rojcarranza/praiselineup/issues/1554) |
| `SongbookSettings`, Reaches | Fixed: the owner blocked the group open on a person's phone: a capo set on a Songbook song reached their other devices only once the block ended. | [#1691](https://github.com/rojcarranza/praiselineup/issues/1691) |
| `SongbookSettings`, OnlyOwn | Fixed: a person set a capo with no connection, their sign-in ended and somebody else signed in: at the first person's next sign-in, the other person's capo went to the server as theirs. | [#1554](https://github.com/rojcarranza/praiselineup/issues/1554) |
| `SongbookSwitch`, OnlyOwn | Fixed: a person turned the Songbook switch with no connection, signed out keeping their songs, or their sign-in was ended, and somebody else signed in: the choice went to that person's account. On a phone that began as Just me, a choice the first account already had went there too. | [#1650](https://github.com/rojcarranza/praiselineup/issues/1650) |
| `SongbookSwitch`, SentOnce | Fixed: a person who began as Just me signed in again after they had turned the switch on another phone: this phone's older choice went over the newer one. | [#1650](https://github.com/rojcarranza/praiselineup/issues/1650) |
| `SongbookSwitch`, Reaches | Fixed: a person left while the switch was on its way and signed in again before the answer came: the choice stayed on the phone until the next launch. | [#1650](https://github.com/rojcarranza/praiselineup/issues/1650) |
| `SoundSession`, R12 | Fixed: a person left the Tuner page in the moment before its listen began, and the microphone opened with the page gone. | [#1504](https://github.com/rojcarranza/praiselineup/issues/1504) |
| `SoundSession`, R12 | Fixed: a person put the app behind another one or locked the phone on the Tuner page, and the microphone stayed open, or opened when a call ended there. | [#1504](https://github.com/rojcarranza/praiselineup/issues/1504) |
| `SoundSession`, R12 | Fixed: a widget or Siri started stage mode over the Tuner page, and the microphone stayed open under it. The spec closed it there and the app did not; a test of the page showed it. | [#1504](https://github.com/rojcarranza/praiselineup/issues/1504) |
| `SoundSession`, TunerComesBack | Fixed: a call ended the note a person was hearing, they tapped Hear the note again during the call, and the tuner stayed silent after it until its page was left and shown again. | [#1528](https://github.com/rojcarranza/praiselineup/issues/1528) |
| `FirstSave`, LastWordsReach | Fixed: a church event was edited after its first save lost its answer, and the edit never reached the server; the next sync took it off the phone. | [#1359](https://github.com/rojcarranza/praiselineup/issues/1359) |
| `FirstSave`, OthersKept | Fixed: a new date's first save lost its answer and another leader changed the script note or link; the phone, where nobody edited the date, sent its old words over theirs. | [#1396](https://github.com/rojcarranza/praiselineup/issues/1396) |
| `FirstSave`, OthersKept | Fixed: a leader changed one word of a church event on a phone that had not read another leader's change to the others, and the old ones came back for everyone. | [#1649](https://github.com/rojcarranza/praiselineup/issues/1649) |
| `FirstSave`, AsksAboutEdits | Fixed: a new song's first save lost its answer and another leader changed the song; the phone, where nobody edited it, asked its leader whose words to keep. | [#1399](https://github.com/rojcarranza/praiselineup/issues/1399) |
| `FirstSave`, RemovalReaches | Fixed: a leader removed a new song a setlist uses before its first save was answered, the answer was still in the library, and the song came back for the whole team. | [#1405](https://github.com/rojcarranza/praiselineup/issues/1405) |
| `ProgressMark`, SettingsKept | Fixed: a person changed one setting of a song on a phone that had not read the key, capo, view, text size, columns, notes, diagrams or practice tempo they set on another phone, and the old ones came back on both. | [#1649](https://github.com/rojcarranza/praiselineup/issues/1649) |
| `ProgressMark`, R20 | Fixed: a person marked a Songbook song in Just me, or after they had signed out, and the first pull after sign-in put the server's older, lower mark over it. The same for every setting of the song. | The orders with `marks starter` in [random-orders.txt](../../proofs/cases/app/random-orders.txt) |
| `AddSongIntake`, R14 | Fixed: a PDF with one page of text and one page that is a picture of the sheet was read as a whole song, and saved without the picture page's chords. So was a page the reader could make nothing of, and a document's picture. | [#1476](https://github.com/rojcarranza/praiselineup/issues/1476) |
| `FirstSaves`, R1 | Fixed: a new song or date reached the server and its answer was lost, the server refused it when it was sent again, and the next edit made it there a second time. | [#1484](https://github.com/rojcarranza/praiselineup/issues/1484) |
| `SetlistSongChange`, R6 | Fixed: a leader changed a song's own key, tempo or time signature after a date was planned with it, and phones that had read the date played the new one while the server, and every phone that read the date later, kept the planned one. | The orders with `songtempo`, `songkey` and `songtime` in [R6.txt](../../proofs/cases/R6.txt) |
| `KeyNameCorrection`, CorrectionMovesNoChord | Fixed: a leader corrected the name of a song's key, and every date planned with the song played its chords in another key. | The orders with `keyname` in [R6.txt](../../proofs/cases/R6.txt) |
| `CatalogKeyName`, CorrectionMovesNoChord | Fixed: the owner corrected the name of a licensed catalog song's key while a phone held an unsent change; the date's key, or the person's own, went out by the old name and played other chords. | The orders that start with `catalog` in [R6.txt](../../proofs/cases/R6.txt) |
| `CatalogKeyName`, CorrectionMovesNoChord | Fixed: a key was on its way when the owner corrected the name, and before its phone put it right another leader's phone read it and sent its setlist later, or the owner corrected the name again; the date then played other chords. | The orders with `catalog` and `offline` in [R6.txt](../../proofs/cases/R6.txt), and the run `CatalogKeyName-broken-version-not-said` |
| `NewInAClosedGroup`, StandsOnce | Fixed: a new song or church event lost the answer to its first save and its leader opened another group; the read of the first group put the server's copy beside it. A song kept both rows after the answer. | [#1538](https://github.com/rojcarranza/praiselineup/issues/1538) |
| `NewInAClosedGroup`, RemovedStaysAway | Fixed: a new song or church event removed on the phone after that lost answer came back with the same read, until the removal was sent. | [#1538](https://github.com/rojcarranza/praiselineup/issues/1538) |
| `NewInAClosedGroup`, RefusedStays | Fixed: the server refused a new song and its leader opened another group; the read of the first group took the song off the phone, and what they had typed was lost. | [#1550](https://github.com/rojcarranza/praiselineup/issues/1550) |

`AddSongIntake` came with the change that built what it plans, so its `today` runs show Add song as it was before.
`SoundSession` broke none of its rules until it held the app going behind another one and the wait before a listen starts; the faults it then showed ([#1504](https://github.com/rojcarranza/praiselineup/issues/1504)) are fixed, and its runs `broken-start-waits` and `broken-open-behind` are the app before that.
It also left out a note played during a call: `broken-note-lets-go` is the app before that was fixed ([#1528](https://github.com/rojcarranza/praiselineup/issues/1528)).
`FollowTheLeader-today-tap-on-its-way` shows that a tap on Lead the team that is slow on its way counts as made later than it was, so it can take the lead from a later tap; it does so on the app's own code too.
The three faults `FollowTheLeader` found ([#1353](https://github.com/rojcarranza/praiselineup/issues/1353), [#1354](https://github.com/rojcarranza/praiselineup/issues/1354), [#1355](https://github.com/rojcarranza/praiselineup/issues/1355)) are fixed in the app and the server's live route: the spec now shows them as `R7.broken`, `R8.broken` and `broken-*` runs, each with a guard taken out.
So does `SessionGroups` for [#1356](https://github.com/rojcarranza/praiselineup/issues/1356), [#1357](https://github.com/rojcarranza/praiselineup/issues/1357), [#1358](https://github.com/rojcarranza/praiselineup/issues/1358), [#1391](https://github.com/rojcarranza/praiselineup/issues/1391) and [#1575](https://github.com/rojcarranza/praiselineup/issues/1575): the app drops an answer asked with a sign-in the phone no longer holds, and a list of groups asked for before a join or a leave, or before another list it already kept.
`R9.broken.cfg` and `R11.broken.cfg` show it for [#1496](https://github.com/rojcarranza/praiselineup/issues/1496): the app that left what a person made of a group's songs on the phone.
So does `PushRegistration` for [#1498](https://github.com/rojcarranza/praiselineup/issues/1498): the phone has the server end a sign-in only once no unregister is owed for it, and an app opened again still knows its push token.
`FirstSave` shows [#1359](https://github.com/rojcarranza/praiselineup/issues/1359) the same way, and a second `broken-*` run for the fix itself: an event's words go again only when they were edited on this phone after its first save left, so a phone nobody edited never takes back what another leader changed.
A date does the same for each of its words ([#1396](https://github.com/rojcarranza/praiselineup/issues/1396)): `FirstSave-broken-answer-not-adopted` is the app before that, which also sent a date whole, so an edit to one word sent the others over another leader's.
Now the words nobody edited become the server's, and a change to a date carries only the ones edited on the phone; either is enough for the rule.
An event sends only the words edited on the phone too: `FirstSave-broken-event-goes-whole` is the app before that ([#1649](https://github.com/rojcarranza/praiselineup/issues/1649)).
`ProgressMark-broken-settings-go-whole` is the app before a save named the settings changed on the phone, or a server that does not read those names ([#1649](https://github.com/rojcarranza/praiselineup/issues/1649)).
`ProgressMark-broken-signed-out` is the app before a change made while signed out waited for the person whose settings the phone holds.
`ProgressMark-larger` has no phone signed out, since that and its fourth pick together do not finish in the script's 20 minutes; `R20.cfg` has one.
`SetlistRefused` shows its two the same way: `broken-no-second-try` drops a save the server refuses over a removed song, and `broken-publish-goes-on` leaves the publish behind a refused edit.
`SetlistSync` shows its last three the same way: `broken-publish-leaves-edit` sends no publish after an edit made while Publishing, and `broken-sets-wait-with-note` and `broken-note-with-sets` send a date whole.
For [#1651](https://github.com/rojcarranza/praiselineup/issues/1651), `SongSync-broken-page-saved-twice`, `SetlistSync-broken-publish-sent-twice` and `SetlistSync-broken-sets-sent-twice` are a server that takes a save sent again as a new one.
For [#1705](https://github.com/rojcarranza/praiselineup/issues/1705), `SongSync-broken-archived-says-changed` is the app before the fix, and `SongSync-broken-archived-unread-date` one that asks before it has read the group's dates, so it says removed about a song that a date it does not know plays.
`DatesAndFeed` shows two of the faults of [#1510](https://github.com/rojcarranza/praiselineup/issues/1510) the same way; the guards of the others and of [#1511](https://github.com/rojcarranza/praiselineup/issues/1511) are taken out in `proofs/tla/R28.broken.cfg` and `R29.broken.cfg`.
Its run `broken-closed-date` is the app before [#1581](https://github.com/rojcarranza/praiselineup/issues/1581), where Home took the server's list whole while a change of this phone's waited.
A song takes the answer whole when nobody edited it on the phone ([#1399](https://github.com/rojcarranza/praiselineup/issues/1399)): `FirstSave-broken-song-asks-unedited` is the app before that, and an edit made there still goes or is asked about.
A song removed there before the answer came goes as an edit does ([#1405](https://github.com/rojcarranza/praiselineup/issues/1405)): `FirstSave-broken-removal-not-seen` is the app that compared only the words.
A refused save, by the server or by the phone itself, keeps its key, since the server may hold the thing from an earlier send: `FirstSaves-broken-refusal-forgets-key` is the app that forgot it. `FirstSaves` runs `FirstSave` as a song, a date and an event, each as it is built.
A replay on the app's own code found the first of the two faults of `NewInAClosedGroup` ([#1538](https://github.com/rojcarranza/praiselineup/issues/1538)), and the spec was written with the fix: its runs `broken-takes-all` and `broken-takes-all-removed` are the app before it.
Its run `broken-drops-refused` is the app before [#1550](https://github.com/rojcarranza/praiselineup/issues/1550).
R2's replay holds one fault its spec, which has one group, cannot show ([#1573](https://github.com/rojcarranza/praiselineup/issues/1573)): a leader made a song from one sheet for each of two libraries before anything was sent, and the second replaced the first or kept it from being sent.
It holds another, which the spec takes for a phone with no network ([#1583](https://github.com/rojcarranza/praiselineup/issues/1583)): a leader saved from a song's page after the server ended their sign-in, and the change went to no group.
The specs take a leader who is out of the group for a phone with no network too, so the replays hold [#1729](https://github.com/rojcarranza/praiselineup/issues/1729): a save with a lost answer went as a new one once they were back.

These orders look like faults and are not:

- An edit made while a setlist says Publishing goes to the team with that publish.
- Two leaders who edit one setlist at the same time: the last save wins, as R3 says ([Rules to prove](../ARCHITECTURE.md#rules-to-prove)).
  So a song one leader took out comes back with the next save of a leader whose phone still showed it.
- An unregister that waits for the network is lost when the app is closed, since the old sign-in is kept in memory only, on purpose.
- An edit to a song another leader deleted is dropped, and Settings says so.
- Two leaders who open stage mode in the same moment both hear that nobody leads, and the later one gets the lead.
- A new song or event whose answer was lost and whose save sent again is refused stands beside the server's copy until it is sent again or deleted: no list says that the two are one.
- A tuner opened during a call reads No microphone until its page is left and shown again.

## Which state machines have a spec

A machine has a spec when people, phones, requests on their way or a restart can come between its moves.
The names are the ones in the map files (`ios/PraiseLineup/.architecture.json` and `ios/Packages/.architecture.json`).

| Spec | Machines |
| --- | --- |
| `SongSync` | outbox, song conflict, edit chart newer chart |
| `SetlistSync`, in `proofs/tla/` | setlist, ready marks, team tempo and key, and the outbox for one date |
| `FirstSave` | first save |
| `SetlistSongChange`, in `proofs/tla/` | the same with a change of the song itself, which a planned date does not follow |
| `KeyNameCorrection`, in `proofs/tla/` | outbox, song conflict, and the keys of the dates and people that count from a song's |
| `CatalogKeyName`, in `proofs/tla/` | outbox, and the keys of the dates and people that count from a licensed catalog song's |
| `SetlistRefused`, in `proofs/tla/` | the same as `SetlistSync` with saves the server refuses, over a song another leader took out or for a reason of its own |
| `NewInAClosedGroup` | first save, for what the phone lists while its group is read and not open |
| `SessionGroups`, in `proofs/tla/` | session, group rows, and what the phone keeps of songs beside them: saved versions, settings, drawings and notes |
| `SongbookSettings` | session, for a Songbook song's settings on the phone and on the server |
| `SongbookSwitch` | session, for the Songbook switch on the phone and on the account |
| `PushRegistration`, in `proofs/tla/` | push device, and when the server ends a sign-in |
| `GroupContent`, in `proofs/tla/` | group rows, stage run, and every place outside the app's pages that shows a group |
| `StageOffline`, in `proofs/tla/` | stage run, for a set with no connection, and the songs and setlists a phone keeps of each group |
| `StageQuiet`, in `proofs/tla/` | stage run, for what the app holds back during a set, and song conflict, for when it asks |
| `DatesAndFeed`, in `proofs/tla/` | date list, first save once refused, and the outbox for dates, church events and posts |
| `FollowTheLeader`, in `proofs/tla/` | follow the leader |
| `SoundSession`, in `proofs/tla/` | audio session, audio run, tuner microphone, chime, click owner |
| `AddSongIntake` | import run, picture check walk |
| `ChordTimingStays`, in `proofs/tla/` | chord timing, for where a timing may go |
| `OwnSongsStay`, in `proofs/tla/` | session and group rows, for where a new song goes and what leaving takes |

`AwayDates` and `AwayFirstRead` cover no machine of the map files: they are the marks that say a person's away dates still wait to be sent, and that a phone has not read them yet, and whose the list is.
`ProgressMark`, in `proofs/tla/`, covers no machine of the app: it is a person's settings for a song, their progress mark (rule R20) and one other, which go to their other phones.
`TaskSimulators`, in `proofs/tla/`, covers none either: it is the sharing of simulators between tasks on one Mac, in `ios/Tools/task_simulator.sh`.
`ProofBuilds` covers none either: it is which kept build folder each proof check on one Mac gets, in `proofs/cases/app/build.sh` and `folder.py` ([ARCHITECTURE.md](../ARCHITECTURE.md#rules-to-prove)).

The others have none, and unit tests pin their moves:

- One phone, with nobody and nothing between two moves: edit chart side, edit chart focus, chart follow, stage run (its pages; the specs above cover the rest of it), practice loop, tools metronome, note follower, strum check, first run, drawing undo, song editor sitting, review list request, calendar link, share panel, who can make it.
- Waits for an answer and drops a late one itself, by a number, a key or an address: recording, recording picker, congregation link, chord timing (which song is timed when), read this page, versions load.
- Holds only what the last answer said, one request at a time: sync status, group block, apple music access, owner admin read.
- Follows a first save, which `FirstSave` covers, and adds a new id or a sent mark to it: date identity, event identity, post delivery, event delivery.
